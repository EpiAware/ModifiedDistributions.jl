# ModifiedDistributions × QuadGK
#
# The numeric cumulative-hazard path for `Modified` on a continuous base. When
# the modification has no closed form — a callable time-varying `effect(t)`
# (any link), or a scalar effect under a general link (neither log nor
# identity) — the modified survival needs the integral
#
#   H*(t) = ∫ₘᵗ max(g⁻¹(g(h(u)) + effect(u)), 0) du,
#
# with h(u) = f(u)/S(u) the base hazard, g the link and m the support minimum.
# Core routes those cases through the `_numeric_logccdf` / `_numeric_logpdf`
# seams (with a fallback that asks for a backend); this extension specialises
# them on the numeric-path type set using QuadGK's adaptive quadrature. The
# hazard is clamped at zero because a rate is non-negative (matching the
# identity closed form's clamp).
#
# Function owner: ModifiedDistributions (the `_numeric_*` seams). Type owner:
# ModifiedDistributions (`Modified`). QuadGK owns `quadgk`. No piracy.
#
# AD: `quadgk` is pure Julia, so a ForwardDiff `Dual` flows through the
# integrand — differentiating a numeric-path `Modified` with respect to a
# parameter of `effect` or the base works. Enzyme/Mooncake through the
# quadrature, and routing the base hazard through EpiAwareADTools' AD-safe
# survival for multi-backend safety when a numeric-path `Modified` is a
# convolution component, are follow-ups.
module ModifiedDistributionsQuadGKExt

using QuadGK: quadgk_segbuf, cachedrule
using Distributions: minimum, maximum
using EpiAwareADTools: primal
import ModifiedDistributions: _numeric_logccdf, _numeric_logpdf, _quadgk_plan,
    _numeric_tilt_mgf, _numeric_tilt_cdf, _numeric_tilt_ccdf,
    _numeric_timethin_mass, _numeric_timethin_cdf, _numeric_timethin_ccdf
using ModifiedDistributions: Modified, Tilted, TimeThinned, _NumericModified,
    get_dist, get_effect, get_link, _raw_mod_hazard, _mod_hazard,
    _scan_crossings, _scan_upper, _primal_dist
using Distributions: Distributions, UnivariateDistribution

# Locate the clamp knots in `(lo, hi)`: the points where the unclamped modified
# hazard crosses zero, so the clamped integrand switches between active and
# clamped. Handing these to `quadgk` as subdivision points is essential — a
# bare adaptive rule can sample only clamped points, estimate the error as zero
# and never subdivide, silently returning an integral of zero over a mostly
# clamped interval. Delegates the scan-and-bisect to `_scan_crossings` (shared
# with the `_IdentityModified` closed form's clamp knots). Skipped for an
# unbounded-below base (an additive clamp there is ill-posed anyway; a
# proportional effect never clamps, so there are no interior knots to find).
_primal_effect(eff::Function) = u -> primal(eff(u))
_primal_effect(eff) = primal(eff)

function _primal_numeric(d::Modified)
    return Modified(
        _primal_dist(get_dist(d)),
        _primal_effect(get_effect(d)),
        get_link(d)
    )
end

function _clamp_knots(d::Modified, lo::Real, hi::Real)
    lo_p = float(primal(lo))
    hi_p = float(primal(hi))
    (isfinite(lo_p) && isfinite(hi_p)) || return typeof(lo_p + hi_p)[]
    d_p = _primal_numeric(d)
    return _scan_crossings(u -> primal(_raw_mod_hazard(d_p, u)), lo_p, hi_p)
end

# Evaluate the 15-point symmetric Gauss-Kronrod rule on one primal subinterval
# `[a, b]` using pure arithmetic over `_mod_hazard(d, u)`, keeping Mooncake
# and Enzyme reverse mode clear of `QuadGK.cachedrule` (`try/catch`) and
# `QuadGKEnzymeExt`.
function _kronrod_segment(d::Modified, a::Real, b::Real, xk, wk)
    s = convert(eltype(xk), 0.5) * (b - a)
    mid = a + s
    seg_sum = _mod_hazard(d, mid) * wk[end]
    for i in 1:(length(wk) - 1)
        dx = xk[i] * s
        seg_sum += (_mod_hazard(d, mid + dx) + _mod_hazard(d, mid - dx)) * wk[i]
    end
    return seg_sum * s
end

# The `(a, b)` ends of each mesh segment, typed by the primal bound: `quadgk`
# does not infer a concrete segment type, and the plan's type fixes the type of
# every integral summed over it.
_segments(segbuf, ::Type{T}) where {T} = Tuple{T, T}[(s.a, s.b) for s in segbuf]

# Points that bracket the bulk of `dist` inside `(lo, hi)`. A first pass over
# the whole range can put no node inside a narrow peak, read zero everywhere and
# stop, so the mesh always starts from these.
function _bulk_points(dist_p, lo::T, hi::T) where {T}
    points = T[
        Distributions.quantile(dist_p, p)
            for p in (1.0e-8, 0.01, 0.5, 0.99, 1 - 1.0e-8)
    ]
    return unique!(sort!(filter!(t -> lo < t < hi, points)))
end

function _quadgk_plan(d::Modified, m_p::Real, xf_p::Real)
    d_p = _primal_numeric(d)
    scan_hi = min(xf_p, _scan_upper(get_dist(d_p)))
    knots = _clamp_knots(d_p, m_p, scan_hi)
    append!(knots, _bulk_points(get_dist(d_p), m_p, xf_p))
    unique!(sort!(knots))
    _, _, segbuf = quadgk_segbuf(
        u -> primal(_mod_hazard(d_p, u)), m_p, knots..., xf_p
    )
    xk, wk, _ = cachedrule(typeof(xf_p), 7)
    segs_p = _segments(segbuf, typeof(xf_p))
    hm_raw = primal(_mod_hazard(d_p, m_p))
    hx_raw = primal(_mod_hazard(d_p, xf_p))
    hm_p = isfinite(hm_raw) ? hm_raw : zero(hm_raw)
    hx_p = isfinite(hx_raw) ? hx_raw : zero(hx_raw)
    return (segs_p, xk, wk, hm_p, hx_p)
end

# The modified cumulative hazard H*(x) = ∫ₘˣ h*(u) du. Clamp knots, adaptive
# QuadGK subdivision, cached Kronrod nodes/weights, and primal boundary
# hazards `(hm_p, hx_p)` are structural mesh data planned in `_quadgk_plan`
# (held non-differentiable by the AD extensions). Summation over the resolved
# segments runs in pure Julia outside `_quadgk_plan`, with branchless
# first-order Leibniz boundary terms `(xf_raw - xf_p) * hx_p - (m_raw - m_p) *
# hm_p` that propagate `∂H*/∂x` and `∂H*/∂m` across forward and reverse AD
# without evaluating `_mod_hazard` on active parameters at a singular boundary
# `m_p = 0`.
function _cumhazard(d::Modified, x::Real)
    m_raw = float(minimum(get_dist(d)))
    xf_raw = max(float(x), m_raw)
    m_p = primal(m_raw)
    xf_p = primal(xf_raw)
    if xf_p <= m_p
        hi_p = float(primal(maximum(get_dist(d))))
        probe = isfinite(hi_p) && hi_p > m_p ? (m_p + hi_p) / 2 : m_p + one(m_p)
        return zero(
            promote_type(
                typeof(m_raw), typeof(xf_raw), typeof(_mod_hazard(d, probe))
            )
        )
    end
    segs, xk, wk, hm_p, hx_p = _quadgk_plan(d, m_p, xf_p)
    seg1 = segs[1]
    total = _kronrod_segment(d, seg1[1], seg1[2], xk, wk)
    for idx in 2:length(segs)
        seg = segs[idx]
        total += _kronrod_segment(d, seg[1], seg[2], xk, wk)
    end
    return total + (xf_raw - xf_p) * hx_p - (m_raw - m_p) * hm_p
end

# logS*(x) = -H*(x). The caller (`logccdf`) has already returned 0 at or below
# the support minimum, so `x` is strictly inside the support here.
_numeric_logccdf(d::_NumericModified, x::Real) = -_cumhazard(d, x)

# logf*(x) = log h*(x) - H*(x). Where the clamped hazard is zero the density is
# zero (log-density -Inf). The caller (`logpdf`) already screened `insupport`.
# The -Inf sentinel is typed from the cumulative hazard so it carries the same
# AD tag as the non-zero branch (keeping the return type stable).
function _numeric_logpdf(d::_NumericModified, x::Real)
    hstar = _mod_hazard(d, x)
    cumhaz = _cumhazard(d, x)
    (hstar > zero(hstar) && isfinite(cumhaz)) || return oftype(cumhaz, -Inf)
    return log(hstar) - cumhaz
end

# --- Weighted integrals: exponential tilting and time-varying thinning -------
#
# The tilted law's normalising constant `E[exp(rate * T)]` (for a base with no
# closed-form mgf) and its cdf, and the mass and cdf of a law thinned by a
# detection probability `p(t)`, are integrals of `w(t) * pdf(dist, t)` for a
# weight `w`. They follow the same plan as the cumulative hazard above: the
# adaptive mesh is planned on primal values (`_quadgk_plan`, held outside AD),
# and a fixed Kronrod rule over the mesh differentiates in pure Julia. An
# integral to an infinite upper bound maps `u in [0, 1)` to
# `t = lo + u / (1 - u)`.

# The weight `exp(rate * t)` of a tilt; a detection probability is its own
# function.
struct _TiltWeight{T}
    rate::T
end

_primal_weight(w::_TiltWeight) = _TiltWeight(primal(w.rate))
_primal_weight(w::Function) = t -> primal(w(t))

# The weight at `t`.
_weight(w::_TiltWeight, t) = exp(w.rate * t)
function _weight(w::Function, t)
    p = w(t)
    (zero(p) <= p <= one(p)) || throw(
        DomainError(
            t,
            "the detection probability must lie in [0, 1], but p($(t)) = $(p)",
        )
    )
    return p
end

# `w(t) * pdf(dist, t)`, or zero where it is not finite (a singular boundary
# density). A tilt multiplies on the log scale to keep a large `rate * t`
# finite.
function _density(dist, w::_TiltWeight, t)
    g = exp(w.rate * t + Distributions.logpdf(dist, t))
    return isfinite(g) ? g : zero(g)
end
function _density(dist, w::Function, t)
    g = _weight(w, t) * Distributions.pdf(dist, t)
    return isfinite(g) ? g : zero(g)
end

# The density at an integration boundary, for the first-order boundary terms.
# A boundary with no density (a support edge such as `0` for a `LogNormal`)
# contributes nothing; it is not evaluated through `logpdf`, whose forward-mode
# derivative at the edge is `0 * Inf = NaN`.
function _boundary_density(dist, w, t)
    p = Distributions.pdf(dist, t)
    return p > 0 && isfinite(p) ? _weight(w, t) * p : zero(p * _weight(w, t))
end

# The integrand on the half line, as a function of the mapped variable `u`.
function _density_u(dist, w, lo, u)
    return _density(dist, w, lo + u / (1 - u)) / (1 - u)^2
end

# An integrand that does not decay on an infinite range has no finite integral;
# the log-density at far quantiles catches a divergent tilt before the
# integrator spends its evaluation budget on it. A detection probability is at
# most one, so it always decays with the base.
_check_decay(dist_p, w) = nothing
function _check_decay(dist_p, w::_TiltWeight)
    far = Distributions.quantile(dist_p, 1 - 1.0e-9)
    farther = Distributions.quantile(dist_p, 1 - 1.0e-12)
    grows = w.rate * farther + Distributions.logpdf(dist_p, farther) >
        w.rate * far + Distributions.logpdf(dist_p, far)
    return grows && throw(
        DomainError(
            w.rate,
            "the tilted density does not decay: E[exp(rate * T)] is not finite"
        )
    )
end

# The mesh for the integral over `[lo, hi]` on primal values, and the cached
# Kronrod rule.
function _quadgk_plan(dist_p, w_p, lo_p, hi_p)
    bulk = _bulk_points(dist_p, lo_p, hi_p)
    if isfinite(hi_p)
        _, _, segbuf = quadgk_segbuf(
            t -> _density(dist_p, w_p, t), lo_p, bulk..., hi_p
        )
    else
        _check_decay(dist_p, w_p)
        mapped = [(t - lo_p) / (1 + t - lo_p) for t in bulk]
        # A divergent integrand surfaces as a non-finite value in the rule.
        segbuf = try
            last(
                quadgk_segbuf(
                    u -> _density_u(dist_p, w_p, lo_p, u), zero(lo_p),
                    mapped..., one(lo_p)
                )
            )
        catch err
            err isa DomainError || rethrow()
            throw(
                DomainError(
                    lo_p,
                    "the integrand does not decay: the integral is not finite"
                )
            )
        end
    end
    xk, wk, _ = cachedrule(typeof(lo_p), 7)
    return _segments(segbuf, typeof(lo_p)), xk, wk
end

function _kronrod_weighted(dist, w, a, b, xk, wk)
    s = convert(eltype(xk), 0.5) * (b - a)
    mid = a + s
    seg_sum = _density(dist, w, mid) * wk[end]
    for i in 1:(length(wk) - 1)
        dx = xk[i] * s
        seg_sum += (
            _density(dist, w, mid + dx) + _density(dist, w, mid - dx)
        ) * wk[i]
    end
    return seg_sum * s
end

function _kronrod_halfline(dist, w, lo, a, b, xk, wk)
    s = convert(eltype(xk), 0.5) * (b - a)
    mid = a + s
    seg_sum = _density_u(dist, w, lo, mid) * wk[end]
    for i in 1:(length(wk) - 1)
        dx = xk[i] * s
        seg_sum += (
            _density_u(dist, w, lo, mid + dx) +
                _density_u(dist, w, lo, mid - dx)
        ) * wk[i]
    end
    return seg_sum * s
end

# The integral of `w(t) * pdf(dist, t)` over `[lo, hi]`, with first-order
# boundary terms for an active `lo` or `hi`. The support minimum must be
# finite.
function _weighted_integral(dist, w, lo, hi)
    lo_p = float(primal(lo))
    isfinite(lo_p) || throw(
        ArgumentError(
            "a numeric integral needs a base bounded below; " *
                "$(nameof(typeof(dist))) has minimum $(lo_p)"
        )
    )
    hi_p = float(primal(hi))
    dist_p = _primal_dist(dist)
    w_p = _primal_weight(w)
    segs, xk, wk = _quadgk_plan(dist_p, w_p, lo_p, hi_p)
    glo = _boundary_density(dist_p, w_p, lo_p)
    seg1 = segs[1]
    if isfinite(hi_p)
        total = _kronrod_weighted(dist, w, seg1[1], seg1[2], xk, wk)
        for idx in 2:length(segs)
            seg = segs[idx]
            total += _kronrod_weighted(dist, w, seg[1], seg[2], xk, wk)
        end
        ghi = _boundary_density(dist_p, w_p, hi_p)
        return total + (hi - hi_p) * ghi - (lo - lo_p) * glo
    end
    total = _kronrod_halfline(dist, w, lo_p, seg1[1], seg1[2], xk, wk)
    for idx in 2:length(segs)
        seg = segs[idx]
        total += _kronrod_halfline(dist, w, lo_p, seg[1], seg[2], xk, wk)
    end
    return total - (lo - lo_p) * glo
end

# `E[exp(rate * T)]` for a base with no closed-form mgf.
function _numeric_tilt_mgf(dist::UnivariateDistribution, rate::Real)
    lo = float(Distributions.minimum(dist))
    hi = float(Distributions.maximum(dist))
    return _weighted_integral(dist, _TiltWeight(rate), lo, hi)
end

function _numeric_tilt_cdf(d::Tilted, x::Real)
    lo = float(Distributions.minimum(d.dist))
    w = _TiltWeight(d.rate)
    return _weighted_integral(get_dist(d), w, lo, float(x)) * exp(-d.logmgf)
end

# The upper tail of a tilt, integrated directly from `x` so a far-tail
# probability keeps its relative precision.
function _numeric_tilt_ccdf(d::Tilted, x::Real)
    hi = float(Distributions.maximum(d.dist))
    w = _TiltWeight(d.rate)
    return _weighted_integral(get_dist(d), w, float(x), hi) * exp(-d.logmgf)
end

# The mass and the cdf of a time-thinned law.
function _numeric_timethin_mass(dist::UnivariateDistribution, prob::Function)
    lo = float(Distributions.minimum(dist))
    hi = float(Distributions.maximum(dist))
    return _weighted_integral(dist, prob, lo, hi)
end

function _numeric_timethin_ccdf(d::TimeThinned, x::Real)
    hi = float(Distributions.maximum(d.dist))
    return 1 - d.mass + _weighted_integral(get_dist(d), d.prob, float(x), hi)
end

function _numeric_timethin_cdf(d::TimeThinned, x::Real)
    lo = float(Distributions.minimum(d.dist))
    return _weighted_integral(get_dist(d), d.prob, lo, float(x))
end

end # module
