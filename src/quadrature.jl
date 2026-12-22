# Numeric integrals for the laws with no closed form: the cumulative hazard of a
# `Modified` with a callable effect or a general link, the normaliser and cdf of
# a `Tilted`, the mass and cdf of a `TimeThinned`, and the moments of all three.
#
# Each integral is planned on primal values: `_quadgk_plan` picks an adaptive
# mesh, and the Enzyme and Mooncake extensions mark it inactive. A fixed Kronrod
# rule over that mesh is then summed in plain Julia, which every AD backend
# differentiates.

# Locate the clamp knots in `(lo, hi)`: the points where the unclamped modified
# hazard crosses zero, so the clamped integrand switches between active and
# clamped. A bare adaptive rule can sample only clamped points, estimate the
# error as zero and return zero for a mostly clamped interval, so the mesh
# starts from these. An unbounded range has none to find.
function _clamp_knots(d::Modified, lo::Real, hi::Real)
    lo_p = float(primal(lo))
    hi_p = float(primal(hi))
    (isfinite(lo_p) && isfinite(hi_p)) || return typeof(lo_p + hi_p)[]
    d_p = _primal_dist(d)
    return _scan_crossings(u -> primal(_raw_mod_hazard(d_p, u)), lo_p, hi_p)
end

# The inverse of the log link is never negative, so nothing is clamped.
function _clamp_knots(
        ::Modified{<:Any, <:Any, typeof(LogLink)}, lo::Real, hi::Real
    )
    return typeof(float(primal(lo)) + float(primal(hi)))[]
end

# The 15-point symmetric Gauss-Kronrod rule on one segment `[a, b]`.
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
        _event_quantile(dist_p, p)
            for p in (1.0e-8, 0.01, 0.5, 0.99, 1 - 1.0e-8)
    ]
    return unique!(sort!(filter!(t -> lo < t < hi, points)))
end

function _quadgk_plan(d::Modified, m_p::Real, xf_p::Real)
    d_p = _primal_dist(d)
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

# The modified cumulative hazard H*(x) = ∫ₘˣ h*(u) du, summed over the planned
# segments with branchless first-order Leibniz boundary terms
# `(xf_raw - xf_p) * hx_p - (m_raw - m_p) * hm_p` that propagate `∂H*/∂x` and
# `∂H*/∂m` across forward and reverse AD without evaluating `_mod_hazard` on
# active parameters at a singular boundary `m_p = 0`.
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

# --- Integrals of `w(t) * pdf(dist, t)` for a weight `w` ---------------------
#
# An integral to an infinite upper bound maps `u in [0, 1)` to
# `t = lo + unit * u / (1 - u)`, where `unit` is how far out the law sits. With
# a fixed unit the answer would depend on whether time is in seconds or years.

# The weight `exp(rate * t - logscale)` of a tilt; a detection probability is
# its own function.
struct _TiltWeight{T, S}
    rate::T
    logscale::S
end

function _primal_weight(w::_TiltWeight)
    return _TiltWeight(primal(w.rate), primal(w.logscale))
end
_primal_weight(w::Function) = t -> primal(w(t))

# The weight at `t`.
_weight(w::_TiltWeight, t) = exp(w.rate * t - w.logscale)
_weight(w::Function, t) = _checked_prob(w, t)

# The weight `(t - center)^power` of a moment.
struct _PowerWeight{T}
    center::T
    power::Int
end

_primal_weight(w::_PowerWeight) = _PowerWeight(primal(w.center), w.power)
_weight(w::_PowerWeight, t) = (t - w.center)^w.power

# `w(t) * pdf(dist, t)`, or zero where it is not finite (a singular boundary
# density). A tilt multiplies on the log scale to keep a large `rate * t`
# finite.
function _density(dist, w::_TiltWeight, t)
    g = exp(w.rate * t - w.logscale + logpdf(dist, t))
    return isfinite(g) ? g : zero(g)
end
function _density(dist, w, t)
    g = _weight(w, t) * pdf(dist, t)
    return isfinite(g) ? g : zero(g)
end

# The density at an integration boundary, for the first-order boundary terms.
# A boundary with no density (a support edge such as `0` for a `LogNormal`)
# contributes nothing; it is not evaluated through `logpdf`, whose forward-mode
# derivative at the edge is `0 * Inf = NaN`.
function _boundary_density(dist, w, t)
    p = pdf(dist, t)
    return p > 0 && isfinite(p) ? _weight(w, t) * p : zero(p * _weight(w, t))
end

# The integrand on the half line, as a function of the mapped variable `u`.
function _density_u(dist, w, lo, unit, u)
    return _density(dist, w, lo + unit * u / (1 - u)) * unit / (1 - u)^2
end

# An integrand that does not decay on an infinite range has no finite integral.
# A detection probability is at most one, so it decays with the base, and
# `_tilt_bulk` finds a tilt that diverges.
_check_decay(dist_p, w) = nothing
# A moment is finite only if `t * w(t) * pdf(t)` falls in the tail.
function _check_decay(dist_p, w::_PowerWeight)
    lo = minimum(dist_p)
    far = _event_quantile(dist_p, 1 - 1.0e-12) - lo
    size(t) = t * _density(dist_p, w, lo + t)
    size(10 * far) > size(far) && throw(
        DomainError(
            w.power,
            "the moment of this order is infinite or too large to integrate"
        )
    )
    return nothing
end

# The log of the mass of a tilted law per unit of `y`, where `t = lo + exp(y)`.
# Unlike the density in `t`, it falls away at both ends of the range, even where
# the density is infinite at the minimum.
function _tilt_height(dist_p, rate, lo, y)
    t = lo + exp(y)
    return isfinite(t) && insupport(dist_p, t) ?
        rate * t + logpdf(dist_p, t) + y : oftype(y, -Inf)
end

# Where the mass of a tilted law peaks in `y`, and the points on each side where
# it is negligible.
function _tilt_bulk(dist_p, rate)
    lo = float(minimum(dist_p))
    centre = _event_quantile(dist_p, 0.5) - lo
    step = log1p((_event_quantile(dist_p, 0.84) - lo - centre) / centre)
    height(y) = _tilt_height(dist_p, rate, lo, y)
    peak = _climb(height, log(centre), step)
    negligible = height(peak) - 40
    # Under a positive rate a tail heavier than exponential, such as that of a
    # `LogNormal`, can fall before it grows, so look at the end of the range.
    (negligible == Inf || height(log(1.0e300)) > negligible) &&
        _throw_divergent_tilt(rate)
    left, right = _reach.(height, peak, (-step, step), negligible)
    return peak, (left, right)
end

# The highest point near `y`, which can be far off: the steps get longer while
# they help.
function _climb(height, y, first_step)
    step = first_step
    while step > 1.0e-3 * first_step
        next = argmax(height, (y, y - step, y + step))
        step = next == y ? step / 4 : 2 * step
        y = next
    end
    return y
end

function _reach(height, peak, step, negligible)
    while height(peak + step) > negligible
        step *= 2
    end
    return step
end

@noinline function _throw_divergent_tilt(rate)
    throw(
        DomainError(
            rate,
            "the tilted density does not decay, so E[exp(rate * T)] is not " *
                "finite; truncate a distribution with a heavy tail before " *
                "tilting it upwards"
        )
    )
end

# Points the mesh starts from, and the unit for the map of an infinite range:
# how far the law sits above its minimum. The points are the bulk of the base
# or, for a tilt, the peak and how far the mass reaches on each side of it.
function _mesh_start(dist_p, w, lo, hi)
    unit = _event_quantile(dist_p, 0.5) - minimum(dist_p)
    return _bulk_points(dist_p, lo, hi), oftype(lo, unit)
end
function _mesh_start(dist_p, w::_TiltWeight, lo, hi)
    peak, reach = _tilt_bulk(dist_p, w.rate)
    steps = (0, reach..., (reach ./ 2)..., (reach ./ 4)...)
    points = [oftype(lo, minimum(dist_p) + exp(peak + dy)) for dy in steps]
    filter!(t -> lo < t < hi, points)
    return unique!(sort!(points)), oftype(lo, exp(peak))
end

# The mesh for the integral over `[lo, hi]` on primal values, the cached Kronrod
# rule, and the unit of the map.
function _quadgk_plan(dist_p, w_p, lo_p, hi_p)
    isfinite(hi_p) || _check_decay(dist_p, w_p)
    points, unit = _mesh_start(dist_p, w_p, lo_p, hi_p)
    if isfinite(hi_p)
        _, _, segbuf = quadgk_segbuf(
            t -> _density(dist_p, w_p, t), lo_p, points..., hi_p
        )
    else
        mapped = [(t - lo_p) / (unit + t - lo_p) for t in points]
        # A divergent integrand surfaces as a non-finite value in the rule.
        segbuf = try
            last(
                quadgk_segbuf(
                    u -> _density_u(dist_p, w_p, lo_p, unit, u), zero(lo_p),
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
    return _segments(segbuf, typeof(lo_p)), xk, wk, unit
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

function _kronrod_halfline(dist, w, lo, unit, a, b, xk, wk)
    s = convert(eltype(xk), 0.5) * (b - a)
    mid = a + s
    seg_sum = _density_u(dist, w, lo, unit, mid) * wk[end]
    for i in 1:(length(wk) - 1)
        dx = xk[i] * s
        seg_sum += (
            _density_u(dist, w, lo, unit, mid + dx) +
                _density_u(dist, w, lo, unit, mid - dx)
        ) * wk[i]
    end
    return seg_sum * s
end

# The integral of `w(t) * pdf(dist, t)` over `[lo, hi]`, with first-order
# boundary terms for an active `lo` or `hi`.
function _weighted_integral(dist, w, lo, hi)
    lo_p = float(primal(lo))
    hi_p = float(primal(hi))
    dist_p = _primal_dist(dist)
    w_p = _primal_weight(w)
    segs, xk, wk, unit = _quadgk_plan(dist_p, w_p, lo_p, hi_p)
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
    total = _kronrod_halfline(dist, w, lo_p, unit, seg1[1], seg1[2], xk, wk)
    for idx in 2:length(segs)
        seg = segs[idx]
        total += _kronrod_halfline(dist, w, lo_p, unit, seg[1], seg[2], xk, wk)
    end
    return total - (lo - lo_p) * glo
end

# `log(E[exp(rate * T)])` for a base with no closed-form mgf. The density is
# scaled by its height at the peak, so it neither overflows nor vanishes.
function _numeric_log_mgf(dist, rate::Real)
    lo, hi = _finite_minimum(dist), float(maximum(dist))
    logscale = _log_peak(_primal_dist(dist), primal(rate))
    w = _TiltWeight(rate, logscale)
    return logscale + log(_weighted_integral(dist, w, lo, hi))
end

# The height of the peak on primal values, marked inactive as the mesh is.
function _log_peak(dist_p, rate)
    peak, _ = _tilt_bulk(dist_p, rate)
    return _tilt_height(dist_p, rate, float(minimum(dist_p)), peak)
end

function _finite_minimum(dist)
    lo = float(minimum(dist))
    isfinite(primal(lo)) || throw(
        ArgumentError(
            "a numeric integral needs a base bounded below; " *
                "$(nameof(typeof(dist))) has minimum $(primal(lo))"
        )
    )
    return lo
end

function _numeric_tilt_cdf(d::Tilted, x::Real)
    lo = _finite_minimum(d.dist)
    w = _TiltWeight(d.rate, d.logmgf)
    return _weighted_integral(get_dist(d), w, lo, float(x))
end

# The upper tail of a tilt, integrated directly from `x` so a far-tail
# probability keeps its relative precision.
function _numeric_tilt_ccdf(d::Tilted, x::Real)
    hi = float(maximum(d.dist))
    w = _TiltWeight(d.rate, d.logmgf)
    return _weighted_integral(get_dist(d), w, float(x), hi)
end

# The mass and the cdf of a time-thinned law.
function _numeric_timethin_mass(dist, prob::Function)
    lo = _finite_minimum(dist)
    hi = float(maximum(dist))
    return _weighted_integral(dist, prob, lo, hi)
end

function _numeric_timethin_ccdf(d::TimeThinned, x::Real)
    hi = float(maximum(d.dist))
    return 1 - d.mass + _weighted_integral(get_dist(d), d.prob, float(x), hi)
end

function _numeric_timethin_cdf(d::TimeThinned, x::Real)
    lo = _finite_minimum(d.dist)
    return _weighted_integral(get_dist(d), d.prob, lo, float(x))
end

# --- Moments -----------------------------------------------------------------
#
# The mean and variance of the event time, given that the event happens.

const _NumericMoments = Union{Tilted, TimeThinned, _ContinuousModified}

function _moment(d, center, power)
    total = _weighted_integral(
        d, _PowerWeight(center, power), _finite_minimum(d), float(maximum(d))
    )
    return total / occurrence_probability(d)
end

@doc "

Compute the mean by numeric integration, given that the event happens.

See also: [`var`](@ref)
"
mean(d::_NumericMoments) = _moment(d, zero(float(minimum(d))), 1)

@doc "

Compute the variance by numeric integration, given that the event happens.

See also: [`mean`](@ref)
"
var(d::_NumericMoments) = _moment(d, mean(d), 2)

@doc "

Compute the mean from the reconstructed PMF.

See also: [`var`](@ref)
"
mean(d::_DiscreteModified) = sum(first(_discrete_grid(d)) .* _modified_pmf(d))

@doc "

Compute the variance from the reconstructed PMF.

See also: [`mean`](@ref)
"
function var(d::_DiscreteModified)
    return sum((first(_discrete_grid(d)) .- mean(d)) .^ 2 .* _modified_pmf(d))
end
