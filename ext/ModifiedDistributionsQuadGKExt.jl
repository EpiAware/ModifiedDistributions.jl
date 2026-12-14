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
    _numeric_tilt_mgf, _numeric_tilt_cdf
using ModifiedDistributions: Modified, Tilted, _NumericModified, get_dist,
    get_effect, get_link, _raw_mod_hazard, _mod_hazard,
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

function _quadgk_plan(d::Modified, m_p::Real, xf_p::Real)
    d_p = _primal_numeric(d)
    scan_hi = min(xf_p, _scan_upper(get_dist(d_p)))
    knots = _clamp_knots(d_p, m_p, scan_hi)
    _, _, segbuf = quadgk_segbuf(
        u -> primal(_mod_hazard(d_p, u)), m_p, knots..., xf_p
    )
    xk, wk, _ = cachedrule(typeof(xf_p), 7)
    segs_p = [(s.a, s.b) for s in segbuf]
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
# segments runs in pure Julia outside `_quadgk_plan`, with branchless first-order
# Leibniz boundary terms `(xf_raw - xf_p) * hx_p - (m_raw - m_p) * hm_p` that
# propagate `∂H*/∂x` and `∂H*/∂m` across forward and reverse AD without
# evaluating `_mod_hazard` on active parameters at a singular boundary `m_p = 0`.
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

# --- Exponential tilting -----------------------------------------------------
#
# The tilted density's normalising constant `E[exp(rate * T)]` (for a base with
# no closed-form mgf) and its cdf are integrals of `g(t) = exp(rate * t) *
# pdf(dist, t)`. They follow the same plan as the cumulative hazard above: the
# adaptive mesh is planned on primal values (`_quadgk_plan`, held outside AD),
# and a fixed Kronrod rule over the mesh differentiates in pure Julia. An
# integral to an infinite upper bound maps `u in [0, 1)` to
# `t = lo + u / (1 - u)`.

# `exp(rate * t) * pdf(dist, t)`, or zero where it is not finite (a singular
# boundary density).
function _tilt_density(dist, rate, t)
    g = exp(rate * t + Distributions.logpdf(dist, t))
    return isfinite(g) ? g : zero(g)
end

# The density at an integration boundary, for the first-order boundary terms.
# A boundary with no density (a support edge such as `0` for a `LogNormal`)
# contributes nothing; it is not evaluated through `logpdf`, whose forward-mode
# derivative at the edge is `0 * Inf = NaN`.
function _tilt_boundary_density(dist, rate, t)
    p = Distributions.pdf(dist, t)
    return p > 0 && isfinite(p) ? exp(rate * t) * p : zero(p * rate * t)
end

# The integrand on the half line, as a function of the mapped variable `u`.
function _tilt_density_u(dist, rate, lo, u)
    return _tilt_density(dist, rate, lo + u / (1 - u)) / (1 - u)^2
end

# The mesh for `∫ g` over `[lo, hi]` on primal values, and the cached Kronrod rule. An
# integrand that does not decay on an infinite range has no finite integral;
# the log-density at far quantiles catches that before the integrator spends
# its evaluation budget on it.
function _quadgk_plan(dist_p, rate_p, lo_p, hi_p)
    if !isfinite(hi_p)
        far = Distributions.quantile(dist_p, 1 - 1.0e-9)
        farther = Distributions.quantile(dist_p, 1 - 1.0e-12)
        grows = rate_p * farther + Distributions.logpdf(dist_p, farther) >
            rate_p * far + Distributions.logpdf(dist_p, far)
        grows && throw(
            DomainError(
                rate_p,
                "the tilted density does not decay: E[exp(rate * T)] is not finite"
            )
        )
        # A divergent integrand surfaces as a non-finite value in the rule.
        segbuf = try
            last(
                quadgk_segbuf(
                    u -> _tilt_density_u(dist_p, rate_p, lo_p, u),
                    zero(lo_p), one(lo_p)
                )
            )
        catch err
            err isa DomainError || rethrow()
            throw(
                DomainError(
                    rate_p,
                    "the tilted density does not decay: E[exp(rate * T)] is not finite"
                )
            )
        end
    else
        _, _, segbuf = quadgk_segbuf(
            t -> _tilt_density(dist_p, rate_p, t), lo_p, hi_p
        )
    end
    xk, wk, _ = cachedrule(typeof(lo_p), 7)
    return [(s.a, s.b) for s in segbuf], xk, wk
end

function _kronrod_tilt(dist, rate, a, b, xk, wk)
    s = convert(eltype(xk), 0.5) * (b - a)
    mid = a + s
    seg_sum = _tilt_density(dist, rate, mid) * wk[end]
    for i in 1:(length(wk) - 1)
        dx = xk[i] * s
        seg_sum += (
            _tilt_density(dist, rate, mid + dx) +
                _tilt_density(dist, rate, mid - dx)
        ) * wk[i]
    end
    return seg_sum * s
end

function _kronrod_tilt_halfline(dist, rate, lo, a, b, xk, wk)
    s = convert(eltype(xk), 0.5) * (b - a)
    mid = a + s
    seg_sum = _tilt_density_u(dist, rate, lo, mid) * wk[end]
    for i in 1:(length(wk) - 1)
        dx = xk[i] * s
        seg_sum += (
            _tilt_density_u(dist, rate, lo, mid + dx) +
                _tilt_density_u(dist, rate, lo, mid - dx)
        ) * wk[i]
    end
    return seg_sum * s
end

# `∫ g` over `[lo, hi]`, with first-order boundary terms for an active `lo`/`hi`.
function _tilt_integral(dist, rate, lo, hi)
    lo_p = float(primal(lo))
    hi_p = float(primal(hi))
    dist_p = _primal_dist(dist)
    rate_p = primal(rate)
    segs, xk, wk = _quadgk_plan(dist_p, rate_p, lo_p, hi_p)
    glo = _tilt_boundary_density(dist_p, rate_p, lo_p)
    seg1 = segs[1]
    if isfinite(hi_p)
        total = _kronrod_tilt(dist, rate, seg1[1], seg1[2], xk, wk)
        for idx in 2:length(segs)
            seg = segs[idx]
            total += _kronrod_tilt(dist, rate, seg[1], seg[2], xk, wk)
        end
        ghi = _tilt_boundary_density(dist_p, rate_p, hi_p)
        return total + (hi - hi_p) * ghi - (lo - lo_p) * glo
    end
    total = _kronrod_tilt_halfline(
        dist, rate, lo_p, seg1[1], seg1[2], xk, wk
    )
    for idx in 2:length(segs)
        seg = segs[idx]
        total += _kronrod_tilt_halfline(
            dist, rate, lo_p, seg[1], seg[2], xk, wk
        )
    end
    return total - (lo - lo_p) * glo
end

# `E[exp(rate * T)]` for a base with no closed-form mgf. The support minimum
# must be finite.
function _numeric_tilt_mgf(dist::UnivariateDistribution, rate::Real)
    lo = float(Distributions.minimum(dist))
    isfinite(lo) || throw(
        ArgumentError(
            "a numeric tilt needs a base bounded below; " *
                "$(nameof(typeof(dist))) has minimum $(lo)"
        )
    )
    return _tilt_integral(dist, rate, lo, float(Distributions.maximum(dist)))
end

function _numeric_tilt_cdf(d::Tilted, x::Real)
    lo = float(Distributions.minimum(d.dist))
    return _tilt_integral(get_dist(d), d.rate, lo, float(x)) * exp(-d.logmgf)
end

end # module
