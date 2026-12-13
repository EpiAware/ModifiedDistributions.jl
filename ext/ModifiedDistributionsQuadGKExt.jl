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
import ModifiedDistributions: _numeric_logccdf, _numeric_logpdf, _quadgk_plan
using ModifiedDistributions: Modified, _NumericModified, get_dist, get_effect,
    get_link, LogitLink, _logit_strict, _base_hazard,
    _scan_crossings, _scan_upper, _primal_dist

# The hazard modification at `u`: a scalar effect broadcast over time, or a
# callable evaluated at `u`.
_effect_at(effect, u) = effect isa Function ? effect(u) : effect

# The unclamped modified hazard g⁻¹(g(h(u)) + effect(u)), which can dip below
# zero (an additive effect pushing the hazard negative); the clamp knots are
# its sign changes.
#
# `LogitLink`'s forward link is `_logit`, which clamps to keep the discrete
# per-bin path (a genuine probability) finite at a saturated bin. Here the
# base hazard is a rate in [0, ∞), not a probability, so a value outside
# (0, 1) is out of domain and must throw rather than silently pin to the
# clamped constant; `_logit_strict` is the unclamped forward link used only
# on this continuous numeric path.
function _raw_mod_hazard(d::Modified, u)
    link = get_link(d)
    h = _base_hazard(get_dist(d), u)
    g = link === LogitLink ? _logit_strict : link.g
    return link.invlink(g(h) + _effect_at(get_effect(d), u))
end

# The modified hazard h*(u) = max(g⁻¹(g(h(u)) + effect(u)), 0), clamped at zero
# so a rate stays non-negative under any link (an additive effect pushing the
# hazard negative is the canonical case).
function _mod_hazard(d::Modified, u)
    raw = _raw_mod_hazard(d, u)
    return max(raw, zero(raw))
end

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

end # module
