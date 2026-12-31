# Numeric integrals for the laws with no closed form: the cumulative hazard of a
# `Modified` with a callable effect or a general link, the normaliser and cdf of
# a `Tilted`, the mass and cdf of a `TimeThinned`, and the moments of all three.
#
# Each integral is planned on primal values: `_integral_plan` picks an adaptive
# mesh, and the Enzyme and Mooncake extensions mark it inactive. A fixed Kronrod
# rule over that mesh is then summed in plain Julia, which every AD backend
# differentiates.

# The clamp knots in `(lo, hi)`: the points where the unclamped modified hazard
# crosses zero, so the clamped integrand switches between active and clamped.
# A rule can sample only clamped points and take the integral as zero, so the
# mesh starts from these. An unbounded range has none to find.
function _clamp_knots(d_p::Modified, lo::T, hi::T) where {T}
    isfinite(hi) || return T[]
    return _mesh_crossings(
        u -> primal(_raw_mod_hazard(d_p, u)), get_dist(d_p), lo, hi
    )
end

# The inverse of the log link is never negative, so nothing is clamped.
function _clamp_knots(
        ::Modified{<:Any, <:Any, typeof(LogLink)}, ::T, ::T
    ) where {T}
    return T[]
end

# Where the integrand steps at a break of `dist`, the mesh has an edge at the
# break, even when the step is of size zero: its size can still have a
# derivative. A fitted break also takes the step with it as it moves, which the
# fixed mesh does not see, so this adds that. `falls` is how far the integrand
# falls at each break. At an end of the range the fall counts half, and the
# height there is the average of both sides, so that a law and the layer around
# it can share a break. A mesh with no upper end stops at `hi` by itself, as
# where a gate closes, and nothing else has the other half: `limit` is `Inf`.
#
# With `falls` on plain numbers this is right for one derivative.
function _moved_breaks(breaks, falls, lo, hi, limit = hi)
    moved = zero(float(eltype(breaks)))
    for (b, fall) in zip(breaks, falls)
        at = primal(b)
        lo <= at <= hi || continue
        moved += (b - at) * (lo < at < limit ? fall : fall / 2)
    end
    return moved
end

# Work on primal values, and marked inactive as the mesh is. Breaks in the same
# place share the fall between them, so it counts once when they move together.
function _falls(f, breaks, lo::T, hi::T) where {T}
    step = _beside(lo, hi)
    return T[
        lo <= b <= hi ?
            _finite(f(b - step) - f(b + step)) / count(==(b), breaks) : zero(T)
            for b in breaks
    ]
end
function _height_at(f, t, breaks, step)
    return t in breaks ? (f(t - step) + f(t + step)) / 2 : f(t)
end
_beside(lo::T, hi::T) where {T} = cbrt(eps(T))^2 * (hi - lo)
_finite(x) = isfinite(x) ? x : zero(x)

function _hazard_falls(d::Modified, lo, hi)
    d_p = primal_distribution(d)
    return _falls(
        u -> _mod_hazard(d_p, u), density_breaks(get_dist(d_p)), lo, hi
    )
end
function _density_falls(dist, w, lo, hi)
    dist_p, w_p = primal_distribution(dist), _primal_weight(w)
    return _falls(
        t -> _density(dist_p, w_p, t), density_breaks(dist_p), lo, hi
    )
end

# The rule for the modified hazard on one segment.
function _kronrod_segment(d::Modified, a::Real, b::Real, xk, wk)
    return _kronrod(u -> _mod_hazard(d, u), a, b, xk, wk)
end

# The mesh for the integral of `hazard`, a function of the hazard of `base`,
# between the first and last of `ends`.
function _hazard_mesh(hazard, base, ends::Vector{T}, xk, wk, wg) where {T}
    lo, hi = first(ends), last(ends)
    bulk = map(p -> T(_event_quantile(base, p)), _BULK)
    append!(ends, filter(t -> lo < t < hi, bulk))
    # A survival near zero is known only to rounding error, and the hazard
    # divides by it.
    noise(a, b) = min(_MASS_NOISE / ccdf(base, b), 1)
    function missed(a, b, total)
        exact = logccdf_ad_safe(base, a) - logccdf_ad_safe(base, b)
        gap = abs(exact - _kronrod(t -> _base_hazard(base, t), a, b, xk, wk))
        allowed = max(
            _MASS_NOISE, _MESH_TOL * total, (_NOISE + noise(a, b)) * exact
        )
        return (isfinite(gap) && gap > allowed ? gap : zero(gap)), exact
    end
    rule(a, b) = _kronrod_error(hazard, a, b, xk, wk, wg)
    return _mesh(rule, missed, noise, unique!(sort!(ends)))
end

function _integral_plan(d::Modified, m_p::T, xf_p::T) where {T}
    d_p = primal_distribution(d)
    base = get_dist(d_p)
    knots = _clamp_knots(d_p, m_p, xf_p)
    breaks = density_breaks(base)
    inside = filter(t -> m_p < t < xf_p, [knots; breaks...])
    ends = [m_p; inside; xf_p]
    xk, wk, wg = cachedrule(T, 7)
    segs = _hazard_mesh(u -> _mod_hazard(d_p, u), base, ends, xk, wk, wg)
    base_p = get_dist(d_p)
    hm_raw = primal(_mod_hazard(d_p, _off_point_mass(base_p, m_p, xf_p)))
    hx_raw = primal(
        _height_at(
            t -> _mod_hazard(d_p, t), _off_point_mass(base_p, xf_p, m_p),
            breaks, _beside(m_p, xf_p)
        )
    )
    hm_p = isfinite(hm_raw) ? hm_raw : zero(hm_raw)
    hx_p = isfinite(hx_raw) ? hx_raw : zero(hx_raw)
    return (segs, xk, wk, hm_p, hx_p, knots)
end

# The modified cumulative hazard H*(x) = ∫ₘˣ h*(u) du, summed over the planned
# segments with branchless first-order Leibniz boundary terms
# `(xf_raw - xf_p) * hx_p - (m_raw - m_p) * hm_p` that propagate `∂H*/∂x` and
# `∂H*/∂m` across forward and reverse AD without evaluating `_mod_hazard` on
# active parameters at a singular boundary `m_p = 0`. A `Dual` has terms that
# are right for a second derivative too (see `_live_mesh`).
function _cumhazard(d::Modified, x::Real)
    isfinite(primal(minimum(get_dist(d)))) ||
        return _cumhazard_from_tail(d, x)
    return _cumhazard_from(d, x, float(minimum(get_dist(d))))
end

# With no lower end the integral starts where almost nothing has happened. The
# hazard is so small below there that the effect at one point does for it all.
# Only the log link gets here: an added hazard would have no start.
function _cumhazard_from_tail(d::Modified, x::Real)
    start = _low_end(get_dist(d))
    t = min(float(x), start)
    tail = -exp(_effect_at(d.effect, t)) * logccdf_ad_safe(get_dist(d), t)
    return x > start ? tail + _cumhazard_from(d, x, start) : tail
end
_low_end(dist) = float(_event_quantile(primal_distribution(dist), _LOW_TAIL))
const _LOW_TAIL = 1.0e-12

function _cumhazard_from(d::Modified, x::Real, m_raw::Real)
    # No hazard accrues past the end of the support.
    xf_raw = clamp(float(x), m_raw, float(maximum(get_dist(d))))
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
    segs, xk, wk, hm_p, hx_p, knots = _integral_plan(d, m_p, xf_p)
    if _is_live(Base.promote_op(_mod_hazard, typeof(d), typeof(xf_raw)))
        return _live_mesh(
            u -> _mod_hazard(d, u), get_dist(d), m_raw, xf_raw, segs, xk, wk
        ) + sum(_knot_terms(d, knots, _beside(m_p, xf_p)); init = zero(m_p))
    end
    seg1 = segs[1]
    total = _kronrod_segment(d, seg1[1], seg1[2], xk, wk)
    for idx in 2:length(segs)
        seg = segs[idx]
        total += _kronrod_segment(d, seg[1], seg[2], xk, wk)
    end
    total += (xf_raw - xf_p) * hx_p - (m_raw - m_p) * hm_p
    breaks = density_breaks(get_dist(d))
    isempty(breaks) && return total
    return total +
        _moved_breaks(breaks, _hazard_falls(d, m_p, xf_p), m_p, xf_p)
end

# A clamped hazard is zero at a knot, so moving the knot adds nothing to the
# first derivative. It adds a triangle to the second.
function _knot_terms(d::Modified, knots, step)
    return map(knots) do k
        width, slope = _knot_move(u -> _raw_mod_hazard(d, u), k, step)
        abs(slope) * width^2 / 2
    end
end

# How far the zero `k` of `f` moves, which is zero in value, and the slope of
# `f` there.
function _knot_move(f::F, k, step) where {F}
    slope = primal(f(k + step) - f(k - step)) / 2step
    here = f(k)
    width = (primal(here) - here) / slope
    return (isfinite(slope) && !iszero(slope) ? width : zero(width)), slope
end

# The cumulative hazard at each of `xs`. One mesh runs to the furthest point
# and has an edge at every point, so each value is a running total along it.
function _cumhazards(d::Modified, xs)
    m = float(minimum(get_dist(d)))
    # With no lower end each point has its own start.
    isfinite(primal(m)) || return _each_point(_cumhazard, d, xs)
    top = float(maximum(get_dist(d)))
    segs, xk, wk, below, hm_p, hxs_p, knots = _batch_plan(
        d, primal(m), map(primal, xs), primal(top)
    )
    isempty(segs) && return _each_point(_cumhazard, d, xs)
    if _is_live(Base.promote_op(_mod_hazard, typeof(d), eltype(xs)))
        return _live_cumhazards(d, xs, m, top, segs, below, knots, xk, wk)
    end
    total = _kronrod_segment(d, segs[1][1], segs[1][2], xk, wk)
    totals = [zero(total), total]
    for idx in 2:length(segs)
        total += _kronrod_segment(d, segs[idx][1], segs[idx][2], xk, wk)
        push!(totals, total)
    end
    breaks = density_breaks(get_dist(d))
    falls = isempty(breaks) ? () : _hazard_falls(d, segs[1][1], segs[end][2])
    T = promote_type(
        typeof(total), typeof(m), typeof(top), float(eltype(xs)),
        eltype(breaks)
    )
    out = Vector{T}(undef, length(xs))
    for i in eachindex(out)
        x = clamp(float(xs[i]), m, top)
        out[i] = totals[below[i] + 1]
        # The same boundary terms as for one point.
        if below[i] > 0 && isfinite(x)
            out[i] += (x - primal(x)) * hxs_p[i] - (m - primal(m)) * hm_p
            isempty(breaks) ||
                (out[i] += _moved_breaks(breaks, falls, primal(m), primal(x)))
        end
    end
    return out
end

# The same with the terms of `_live_mesh`. The points share the mesh, so each
# has a term for its own move, with the hazard read half way along it.
function _live_cumhazards(d::Modified, xs, m, top, segs, below, knots, xk, wk)
    base, m_p = get_dist(d), primal(m)
    hazard(u) = _mod_hazard(d, u)
    stop = last(segs[end])
    parts = map(seg -> _live_segment(hazard, seg, m, stop, xk, wk), segs)
    totals = cumsum(parts)
    terms = _knot_terms(d, knots, _beside(m_p, stop))
    return map(xs, below) do x_raw, i
        x = clamp(float(x_raw), m, top)
        x_p = primal(x)
        i > 0 && isfinite(x_p) || return zero(totals[1] + (x - x_p))
        # The points are edges too, and those next to the start moved with it.
        edge = _by_start(x_p, m, stop) ? x_p + (m - m_p) : x_p + zero(m - m_p)
        passed = sum(terms[knots .< x_p]; init = zero(x_p))
        totals[i] + _live_end(hazard, base, edge, x, m_p) + passed +
            _live_breaks(hazard, base, m, x, x_p)
    end
end

# The segments up to the furthest of `xs`, split at every point, how many lie
# below each point, and the hazard at the start and at each point.
function _batch_plan(d::Modified, m_p::T, xs, top_p) where {T}
    d_p = primal_distribution(d)
    base = get_dist(d_p)
    points = map(x -> T(clamp(x, m_p, top_p)), xs)
    edges = unique!(sort!(filter(t -> m_p < t < Inf, points)))
    segs = Tuple{T, T}[]
    xk, wk, _ = cachedrule(T, 7)
    hm_p, knots = zero(T), T[]
    if !isempty(edges)
        whole, _, _, hm_p, _, knots = _integral_plan(d, m_p, last(edges))
        for (a, b) in sort!(whole)
            inside = edges[searchsortedfirst(edges, a, lt = <=):end]
            for t in Iterators.takewhile(<(b), inside)
                push!(segs, (a, t))
                a = t
            end
            push!(segs, (a, b))
        end
    end
    ends = map(last, segs)
    below = map(t -> searchsortedlast(ends, t), points)
    hxs_p = map(points) do t
        h = m_p < t < Inf ?
            primal(
                _height_at(
                    u -> _mod_hazard(d_p, u), _off_point_mass(base, t, m_p),
                    density_breaks(base), _beside(m_p, t)
                )
            ) : zero(T)
        isfinite(h) ? T(h) : zero(T)
    end
    return segs, xk, wk, below, T(hm_p), hxs_p, knots
end

# logS*(x) = -H*(x). The caller (`logccdf`) has already returned 0 at or below
# the support minimum, so `x` is strictly inside the support here.
function _numeric_logccdf(d::_NumericModified, x::Real, cumhaz)
    return -_accrued(cumhaz, d, x)
end

# The cumulative hazard at `x`, unless a batch has worked it out.
_accrued(::Nothing, d, x) = _cumhazard(d, x)
_accrued(cumhaz::Real, d, x) = cumhaz

# logf*(x) = log h*(x) - H*(x). Where the clamped hazard is zero the density is
# zero (log-density -Inf). The caller (`logpdf`) already screened `insupport`.
# The -Inf sentinel is typed from the cumulative hazard so it carries the same
# AD tag as the non-zero branch (keeping the return type stable).
function _numeric_logpdf(d::_NumericModified, x::Real, known)
    if d.link === LogLink
        # The log of the hazard is finite where the hazard rounds to zero.
        cumhaz = _accrued(known, d, x)
        isfinite(cumhaz) || return oftype(cumhaz, -Inf)
        return _effect_at(d.effect, x) + _base_loghazard(d.dist, x) - cumhaz
    end
    hstar = _mod_hazard(d, x)
    cumhaz = _accrued(known, d, x)
    (hstar > zero(hstar) && isfinite(cumhaz)) || return oftype(cumhaz, -Inf)
    return log(hstar) - cumhaz
end

# --- Integrals of `w(t) * pdf(dist, t)` for a weight `w` ---------------------

# The weight `exp(rate * t - logscale)` of a tilt; a detection probability is
# its own function.
struct _TiltWeight{T, S}
    rate::T
    logscale::S
end

function _primal_weight(w::_TiltWeight)
    return _TiltWeight(primal(w.rate), primal(w.logscale))
end
_primal_weight(w::_Callable) = t -> primal(w(t))

# The weight at `t`.
_weight(w::_TiltWeight, t) = exp(w.rate * t - w.logscale)
_weight(w::_Callable, t) = _checked_prob(w, t)

# The weight `(t - center)^power` of a moment, times the weight `inner` of the
# law it belongs to.
struct _MomentWeight{W, T}
    inner::W
    center::T
    power::Int
end

function _primal_weight(w::_MomentWeight)
    return _MomentWeight(_primal_weight(w.inner), primal(w.center), w.power)
end
_weight(w::_MomentWeight, t) = (t - w.center)^w.power * _weight(w.inner, t)

# `w(t) * pdf(dist, t)`, or zero where it is not finite (a singular boundary
# density). A tilt multiplies on the log scale to keep a large `rate * t`
# finite.
function _density(dist, w::_TiltWeight, t)
    g = exp(w.rate * t - w.logscale + logpdf(dist, t))
    return isfinite(g) ? g : zero(g)
end
function _density(dist, w::_MomentWeight, t)
    return (t - w.center)^w.power * _density(dist, w.inner, t)
end
function _density(dist, w, t)
    g = _weight(w, t) * pdf(dist, t)
    return isfinite(g) ? g : zero(g)
end

# The weight `inner` less its value at an open end (see `_weighted_integral`).
# `taken_out` is the part of the integral that is worked out without the mesh.
struct _ShiftedWeight{W, T}
    inner::W
    value::T
    taken_out::T
end

function _primal_weight(w::_ShiftedWeight)
    return _ShiftedWeight(
        _primal_weight(w.inner), primal(w.value), primal(w.taken_out)
    )
end
_weight(w::_ShiftedWeight, t) = _weight(w.inner, t) - w.value
function _density(dist, w::_ShiftedWeight, t)
    return _density(dist, w.inner, t) - w.value * pdf(dist, t)
end

# The density at an integration boundary, for the first-order boundary terms.
# A boundary with no density (a support edge such as `0` for a `LogNormal`)
# contributes nothing; it is not evaluated through `logpdf`, whose forward-mode
# derivative at the edge is `0 * Inf = NaN`.
function _boundary_density(dist, w, t)
    p = pdf(dist, t)
    return p > 0 && isfinite(p) ? _weight(w, t) * p : zero(p * _weight(w, t))
end

# The log of the largest weight on `[a, b]`, or a bound on it. A detection
# probability is at most one, and the others are largest at an end.
_log_bound(w::_Callable, a, b) = zero(a)
_log_bound(w::_TiltWeight, a, b) = max(w.rate * a, w.rate * b) - w.logscale
function _log_bound(w::_MomentWeight, a, b)
    return w.power * log(max(abs(a - w.center), abs(b - w.center))) +
        _log_bound(w.inner, a, b)
end
function _log_bound(w::_ShiftedWeight, a, b)
    return log(max(abs(_weight(w, a)), abs(_weight(w, b))))
end

# The log of the mass of a tilted law per unit of `y`, where `t = lo + exp(y)`.
# Unlike the density in `t`, it falls away towards the minimum, even where the
# density is infinite there. A density that is infinite at the maximum has no
# peak, so the last finite height before it is the one to use.
function _tilt_height(dist_p, rate, lo, y)
    t = lo + exp(y)
    isfinite(t) && insupport(dist_p, t) || return oftype(y, -Inf)
    height = rate * t + logpdf(dist_p, t) + y
    return height == Inf ? oftype(y, -Inf) : height
end

# Where the mass of a tilted law peaks in `y`, and the points on each side where
# it is negligible.
function _tilt_bulk(dist_p, rate)
    lo = float(minimum(dist_p))
    height(y) = _tilt_height(dist_p, rate, lo, y)
    # A low quantile can round onto a minimum other than zero.
    quantiles = map(
        p -> max(_event_quantile(dist_p, p), nextfloat(lo)) - lo, _BULK
    )
    spread = log(_event_quantile(dist_p, 0.84) - lo) - log(quantiles[3])
    # Both quantiles can fall on one point mass.
    step = spread <= 0 ? one(spread) : spread
    peak = _climb(height, log(argmax(height ∘ log, quantiles)), step)
    negligible = height(peak) - 40
    # Under a positive rate a tail heavier than exponential, such as that of a
    # `LogNormal`, can fall before it grows, so look at the end of the range.
    far = log(1.0e300)
    (peak > far || height(far) > negligible) && _throw_divergent_tilt(rate)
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

# --- The mesh ----------------------------------------------------------------

const _BULK = (1.0e-8, 0.01, 0.5, 0.99, 1 - 1.0e-8)

# Points the mesh starts from: the bulk of the base and, for a tilt, the peak
# and how far the mass reaches on each side of it, which can be far outside that
# bulk.
_start_points(dist_p, w) = map(p -> _event_quantile(dist_p, p), _BULK)
function _start_points(dist_p, w::Union{_MomentWeight, _ShiftedWeight})
    return _start_points(dist_p, w.inner)
end
function _start_points(dist_p, w::_TiltWeight)
    peak, (left, right) = _tilt_bulk(dist_p, w.rate)
    tilted = map(
        dy -> minimum(dist_p) + exp(peak + dy),
        (left, left / 4, zero(peak), right / 4, right)
    )
    return (map(p -> _event_quantile(dist_p, p), _BULK)..., tilted...)
end

# The mass of `dist` on `[a, b]`, from the tail that loses least to rounding.
function _interval_mass(dist, a, b)
    below, above = cdf(dist, b), ccdf(dist, a)
    return below < above ? below - cdf(dist, a) : above - ccdf(dist, b)
end

# The mesh for the integral over `[lo, hi]` on primal values, and the cached
# Kronrod rule. An infinite `hi` stops where what is left is negligible.
function _integral_plan(dist_p, w_p, lo_p::T, hi_p) where {T}
    xk, wk, wg = cachedrule(T, 7)
    starts = T[_start_points(dist_p, w_p)..., density_breaks(dist_p)...]
    filter!(t -> lo_p + floatmin(T) < t < hi_p, starts)
    ends = [lo_p; unique!(sort!(starts))]
    if isfinite(hi_p)
        push!(ends, hi_p)
    else
        _extend!(ends, dist_p, w_p)
    end
    rule(a, b) = _kronrod_error(
        t -> _density(dist_p, w_p, t), a, b, xk, wk, wg
    )
    function missed(a, b, total)
        mass = _interval_mass(dist_p, a, b)
        gap = abs(mass - _kronrod(t -> pdf(dist_p, t), a, b, xk, wk))
        matters = isfinite(gap) && gap > max(_MASS_NOISE, _NOISE * mass) &&
            log(gap) + _log_bound(w_p, a, b) > log(_MESH_TOL * total)
        return (matters ? gap : zero(gap)), mass
    end
    noise(a, b) = zero(a)
    return _mesh(rule, missed, noise, ends, _taken_out(w_p)), xk, wk
end

_taken_out(w) = false
_taken_out(w::_ShiftedWeight) = abs(w.taken_out)

# Double the range until the weighted mass beyond it is negligible.
function _extend!(ends, dist_p, w_p)
    lo = first(ends)
    length(ends) == 1 &&
        push!(ends, lo + max(abs(lo), _event_quantile(dist_p, 0.5)))
    # A `ccdf` can level off at rounding error or at the error of the base's own
    # numerics, so for a small mass the density stands in for it.
    function log_left(t)
        above = _mass_above(dist_p, t)
        return _log_bound(w_p, t, t) +
            (above > _NOISE ? log(above) : log(t - lo) + logpdf(dist_p, t))
    end
    log_all = maximum(log_left, ends)
    while log_left(last(ends)) > log_all - 40
        next = lo + 2 * (last(ends) - lo)
        isfinite(next) || throw(
            DomainError(next, "the integral is infinite or too large")
        )
        push!(ends, next)
    end
    return ends
end

# The mass of the events that happen after `t`.
function _mass_above(dist, t)
    return is_defective(dist) ?
        max(occurrence_probability(dist) - cdf(dist, t), 0) :
        ccdf_ad_safe(dist, t)
end

const _MESH_TOL = 1.0e-10
const _MESH_MAX = 5_000
const _MESH_SHARED = 2
# A mass below this may be rounding error in a `cdf`.
const _MASS_NOISE = 1.0e-13
# The most that rounding can matter, relative to a segment. It is this large for
# a law that is very narrow for its distance from zero.
const _NOISE = 1.0e-8

# Split segments until two tests hold. The rule on a segment must agree with a
# shorter rule on the same nodes, or else with the rule on its two halves, up to
# a relative rounding error `noise(a, b)`. This alone can miss a narrow peak
# between the nodes, so `missed(a, b, total)` also gives the mass that the rule
# does not find, and the mass that is there.
#
# The `cdf` of a base can be approximate and never agree with its density.
# Splitting then divides the missing mass between the halves, where a missed
# peak stays whole in one of them and ends up as all the mass there. So once
# splitting has divided it `_MESH_SHARED` times, a small part is accepted.
#
# `known` is the size of a part worked out elsewhere, which sets how much an
# error in this one matters.
function _mesh(rule, missed, noise, ends::Vector{T}, known = false) where {T}
    lo = first(ends)
    segs = Tuple{T, T}[]
    pending = [
        (a, b, rule(a, b), T(Inf), T(Inf), 0)
            for (a, b) in zip(ends, ends[2:end])
    ]
    total = sum(seg -> abs(seg[3][1]), pending) + known
    while !isempty(pending)
        a, b, (whole, change), last_change, last_gap, shared = pop!(pending)
        mid = _split_point(a, b, lo)
        halves() = (rule(a, mid), rule(mid, b))
        allowed = max(_MESH_TOL * total, noise(a, b) * abs(whole))
        smooth = change <= allowed
        parts = smooth ? nothing : halves()
        if !isnothing(parts)
            change = abs(sum(first, parts) - whole)
            # A small change that splitting no longer reduces is rounding error.
            smooth = change <= allowed ||
                last_change / 4 < change <= _NOISE * abs(whole)
        end
        gap, mass = smooth ? missed(a, b, total) : (last_gap, zero(whole))
        shared += smooth && !isapprox(gap, last_gap; rtol = 0.1)
        settled = smooth &&
            (gap <= mass / 10 && shared > _MESH_SHARED || iszero(gap))
        length(segs) < _MESH_MAX || error(
            "a numeric integral needs more than $_MESH_MAX segments; is the " *
                "function in it smooth?"
        )
        if settled || !isfinite(whole) || !(a < mid < b)
            push!(segs, (a, b))
        else
            left, right = @something parts halves()
            push!(
                pending, (a, mid, left, change, gap, shared),
                (mid, b, right, change, gap, shared)
            )
            total += max(abs(left[1]) + abs(right[1]) - abs(whole), 0)
        end
    end
    return segs
end

# The middle of a segment, on the log scale when it spans several scales.
function _split_point(a, b, lo)
    return a > lo && b - lo > 4 * (a - lo) ?
        lo + sqrt((a - lo) * (b - lo)) : (a + b) / 2
end

# A node of a rule on `[a, b]`, kept off the ends. A node can round onto an end,
# where a density can be infinite and its derivative is not a number. The same
# happens at a time so small that its inverse overflows.
_node(t::AbstractFloat, a, b) =
    min(max(t, nextfloat(a), a + floatmin(a)), prevfloat(b))
function _node(t, a, b)
    at = primal(t)
    return t + (_node(at, primal(a), primal(b)) - at)
end

# The 15-point symmetric Gauss-Kronrod rule for `f` on one segment.
function _kronrod(f, a, b, xk, wk)
    s = convert(eltype(xk), 0.5) * (b - a)
    mid = a + s
    total = f(_node(mid, a, b)) * wk[end]
    for i in 1:(length(wk) - 1)
        dx = xk[i] * s
        pair = f(_node(mid + dx, a, b)) + f(_node(mid - dx, a, b))
        total += pair * wk[i]
    end
    return total * s
end

# The same sum, and how far it is from the 7-point Gauss rule on every other
# node, for choosing the mesh.
function _kronrod_error(f, a, b, xk, wk, wg)
    s = convert(eltype(xk), 0.5) * (b - a)
    mid = a + s
    middle = f(_node(mid, a, b))
    total, gauss = middle * wk[end], middle * wg[end]
    for i in 1:(length(wk) - 1)
        dx = xk[i] * s
        pair = f(_node(mid + dx, a, b)) + f(_node(mid - dx, a, b))
        total += pair * wk[i]
        iseven(i) && (gauss += pair * wg[i ÷ 2])
    end
    return total * s, abs(total - gauss) * s
end

# The rule for `_density`, written out because Enzyme cannot type a closure over
# a convolution.
function _kronrod_weighted(dist, w, a, b, xk, wk)
    s = convert(eltype(xk), 0.5) * (b - a)
    mid = a + s
    total = _density(dist, w, _node(mid, a, b)) * wk[end]
    for i in 1:(length(wk) - 1)
        dx = xk[i] * s
        pair = _density(dist, w, _node(mid + dx, a, b)) +
            _density(dist, w, _node(mid - dx, a, b))
        total += pair * wk[i]
    end
    return total * s
end

# The expected value of `w(T)` for `T` in `(lo, hi]`, or in `[lo, hi]` with
# `from_start`: an integral over the density and a sum over the point masses.
function _weighted_integral(dist, w, lo, hi; from_start = true)
    isempty(_point_places(dist)) && return _density_integral(dist, w, lo, hi)
    points = _weighted_points(dist, w, lo, hi, from_start)
    return primal(lo) < primal(hi) ?
        points + _density_integral(dist, w, lo, hi) : points
end

# The integral of `w(t) * pdf(dist, t)` over `[lo, hi]`.
#
# Where the density is infinite at an end, some of the mass is closer to that
# end than a floating point number can get. That mass is known from the `cdf`,
# so near the end the weight there is taken out of the integral, and what is
# left vanishes at the end.
function _density_integral(dist, w, lo, hi)
    lo_p, hi_p = promote(float(primal(lo)), float(primal(hi)))
    open_lo, open_hi, near, far = _open_ends(
        primal_distribution(dist), _primal_weight(w), lo_p, hi_p
    )
    open_lo || open_hi || return _mesh_integral(dist, w, lo, hi)
    open_lo && near >= hi_p && return _end_integral(dist, w, lo, hi, lo)
    open_hi && far <= lo_p && return _end_integral(dist, w, lo, hi, hi)
    if !open_hi
        return _end_integral(dist, w, lo, near, lo) +
            _mesh_integral(dist, w, near, hi)
    elseif !open_lo
        return _mesh_integral(dist, w, lo, far) +
            _end_integral(dist, w, far, hi, hi)
    end
    return _end_integral(dist, w, lo, near, lo) +
        _mesh_integral(dist, w, near, far) +
        _end_integral(dist, w, far, hi, hi)
end

# Whether the density is infinite at each end, and where the part next to each
# end stops. Taking out the weight at an end loses digits where the weight
# changes by much, so a part stops before that. Works on primal values and is
# marked inactive as the mesh is.
function _open_ends(dist_p, w_p, lo::T, hi::T) where {T}
    open_lo, open_hi = _is_open(dist_p, w_p, lo), _is_open(dist_p, w_p, hi)
    open_lo || open_hi || return (false, false, lo, hi)
    mid = T(_event_quantile(dist_p, 0.5))
    width = T(_steady_width(w_p))
    return (open_lo, open_hi, min(mid, lo + width), max(mid, hi - width))
end

# The same integral next to `edge`, the end where the density is infinite.
function _end_integral(dist, w, lo, hi, edge)
    value = _weight(w, edge)
    mass = edge === lo ? cdf_ad_safe(dist, hi) : _mass_above(dist, lo)
    taken_out = value * mass
    shifted = _ShiftedWeight(w, promote(value, taken_out)...)
    return taken_out + _mesh_integral(dist, shifted, lo, hi)
end

# Numbers are dense enough at zero to do without this for a detection
# probability, which may have no derivative at time zero.
function _is_open(dist_p, w, t)
    return isfinite(t) && !(iszero(t) && _is_function(w)) &&
        pdf(dist_p, t) == Inf
end
_is_function(w::_Callable) = true
_is_function(w::_MomentWeight) = _is_function(w.inner)
_is_function(w) = false

# How far the weight stays within a factor of three or so.
_steady_width(w::_TiltWeight) = inv(abs(primal(w.rate)))
_steady_width(w::_MomentWeight) = _steady_width(w.inner)
_steady_width(w::_Callable) = Inf

# The integral of `f` over a mesh that moves with what it depends on. The first
# derivative needs only the terms for the ends and the breaks that the plain
# integrals add. A `Dual` may be differentiated again, whether by ForwardDiff or
# by a backend around it, and has these.
#
# An end inside the support has a term, with `f` read half way along the move.
# At an end of the support, where `f` can be infinite or steep, the nodes next
# to it move instead. A break has a term for the fall of `f` there.
function _live_mesh(f::F, dist, lo, hi, segs, xk, wk) where {F}
    from, to, top = primal(lo), primal(hi), maximum(last, segs)
    starts = from == primal(minimum(dist)) ? lo : from + zero(lo - from)
    stops = to == primal(maximum(dist)) ? hi : to + zero(hi)
    total = sum(segs) do seg
        last(seg) == to || return _live_segment(f, seg, starts, top, xk, wk)
        _live_segment(f, (first(seg), stops), starts, top, xk, wk)
    end
    isfinite(to) && (total += _live_end(f, dist, stops, hi, from))
    total -= _live_end(f, dist, starts, lo, top)
    return total + _live_breaks(f, dist, lo, hi, top)
end

# What an end that moved from `edge` to `t` takes in, where `other` is the other
# end of the range.
function _live_end(f::F, dist, edge, t, other) where {F}
    width, at = t - edge, primal(t)
    at_end = at == primal(minimum(dist)) || at == primal(maximum(dist))
    at_end && return zero(width)
    inwards = at < other ? _beside(at, other) : -_beside(other, at)
    at_break = any(b -> primal(b) == at, density_breaks(dist))
    place = at_break ? at + inwards :
        _off_point_mass(dist, at, other)
    height = f(place + (t - at) - width / 2)
    return width * (isfinite(primal(height)) ? height : zero(height))
end

# The edges next to the start go with it, as a density that rises steeply there
# has second derivatives that are large and cancel. Each case has a call of its
# own, so that the types of the edges are known.
function _live_segment(f::F, (a, b), lo, top, xk, wk) where {F}
    move = lo - primal(lo)
    _by_start(a, lo, top) || return _kronrod(f, a, b, xk, wk)
    _by_start(b, lo, top) || return _kronrod(f, a + move, b, xk, wk)
    return _kronrod(f, a + move, b + move, xk, wk)
end
function _by_start(edge, lo, top)
    from = primal(lo)
    return edge isa AbstractFloat && edge - from <= (top - from) / 100
end

function _live_breaks(f::F, dist, lo, hi, top) where {F}
    breaks, from, to = density_breaks(dist), primal(lo), primal(hi)
    step = _beside(from, top)
    return sum(breaks; init = zero(from)) do b
        at = primal(b)
        width = b - at
        from <= at <= top || return zero(width)
        # An end that shares the place of the break has moved with it already.
        at == from && (width -= lo - at)
        at == to && (width -= hi - at)
        fall = f(at - step + width / 2) - f(at + step + width / 2)
        shared = count(c -> primal(c) == at, breaks)
        isfinite(primal(fall)) || return zero(width * fall)
        return width * fall / shared / (from < at < to ? 1 : 2)
    end
end
# Not for a type that Julia cannot work out, where the plain terms do.
_is_live(::Type{T}) where {T} = isconcretetype(T) && !(T <: AbstractFloat)

# The same integral over a planned mesh, with first-order boundary terms for an
# active `lo` or `hi`.
#
# `W` is there for speed: Julia does not specialise on a function that is only
# passed on.
function _mesh_integral(dist, w::W, lo, hi) where {W}
    lo_p, hi_p = promote(float(primal(lo)), float(primal(hi)))
    dist_p = primal_distribution(dist)
    w_p = _primal_weight(w)
    segs, xk, wk = _integral_plan(dist_p, w_p, lo_p, hi_p)
    T = promote_type(typeof(lo), typeof(hi))
    if _is_live(Base.promote_op(_density, typeof(dist), W, T))
        return _live_mesh(t -> _density(dist, w, t), dist, lo, hi, segs, xk, wk)
    end
    seg1 = segs[1]
    total = _kronrod_weighted(dist, w, seg1[1], seg1[2], xk, wk)
    for idx in 2:length(segs)
        seg = segs[idx]
        total += _kronrod_weighted(dist, w, seg[1], seg[2], xk, wk)
    end
    breaks = density_breaks(dist)
    top = maximum(last, segs)
    if !isempty(breaks)
        falls = _density_falls(dist, w, lo_p, top)
        total += _moved_breaks(breaks, falls, lo_p, top, hi_p)
    end
    from, to = _end_densities(dist, w, lo_p, hi_p, top)
    return total + (isfinite(hi_p) ? hi - hi_p : zero(hi)) * to -
        (lo - lo_p) * from
end

# The integrand at each end of the range, on primal values.
function _end_densities(dist, w, lo, hi, top)
    dist_p, w_p = primal_distribution(dist), _primal_weight(w)
    breaks, step = density_breaks(dist_p), _beside(lo, top)
    height(t) = _height_at(
        u -> _boundary_density(dist_p, w_p, u), t, breaks, step
    )
    from = height(_off_point_mass(dist_p, lo, hi))
    isfinite(hi) || return from, zero(from)
    return from, height(_off_point_mass(dist_p, hi, lo))
end

# `log(E[exp(rate * T)])` for a base with no closed-form mgf. The density is
# scaled by its height at the peak, so it neither overflows nor vanishes.
function _numeric_log_mgf(dist, rate::Real)
    lo, hi = _finite_minimum(dist), float(maximum(dist))
    logscale = _log_peak(primal_distribution(dist), primal(rate))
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
    return _weighted_integral(
        get_dist(d), w, float(x), hi; from_start = false
    )
end

# The mass and the cdf of a time-thinned law.
function _numeric_timethin_mass(dist, prob::_Callable)
    lo = _finite_minimum(dist)
    hi = float(maximum(dist))
    return _weighted_integral(dist, prob, lo, hi)
end

function _numeric_timethin_ccdf(d::TimeThinned, x::Real)
    hi = float(maximum(d.dist))
    after = _weighted_integral(
        get_dist(d), d.prob, float(x), hi; from_start = false
    )
    return 1 - d.mass + after
end

function _numeric_timethin_cdf(d::TimeThinned, x::Real)
    lo = _finite_minimum(d.dist)
    return _weighted_integral(get_dist(d), d.prob, lo, float(x))
end

# --- Moments -----------------------------------------------------------------
#
# The mean and variance of the event time, given that the event happens.

const _NumericMoments = Union{Tilted, TimeThinned, _ContinuousModified}

# The law the moments are integrated over, and the weight on it.
_moment_base(d::Tilted) = get_dist(d), _TiltWeight(d.rate, d.logmgf)
_moment_base(d::TimeThinned) = get_dist(d), d.prob
_moment_base(d::_ContinuousModified) = d, Returns(one(eltype(d)))

function _moment(d, center, power)
    base, inner = _moment_base(d)
    total = _weighted_integral(
        base, _MomentWeight(inner, center, power),
        _finite_minimum(base), float(maximum(base))
    )
    return _fraction(total, occurrence_probability(d))
end

# The detection probability jumps at its breaks, so each segment is integrated
# apart. One that starts at `Inf` holds nothing.
function _moment(d::_PiecewiseThinned, center, power)
    base, f = get_dist(d), d.prob
    lo, hi = _finite_minimum(base), float(maximum(base))
    w = _MomentWeight(Returns(one(lo)), center, power)
    n = length(f.probabilities)
    total = sum(1:(count(<(Inf), f.breaks) + 1)) do i
        a = i == 1 ? lo : clamp(f.breaks[i - 1], lo, hi)
        c = i == n ? hi : clamp(f.breaks[i], lo, hi)
        # A break on the edge of the support leaves a segment with no length.
        primal(a) < primal(c) || return zero(eltype(d))
        from_start = primal(a) <= primal(lo) < primal(c)
        return f.probabilities[i] *
            _weighted_integral(base, w, a, c; from_start)
    end
    total += _move_break_masses(base, f, t -> (t - center)^power, lo, hi)
    return _fraction(total, occurrence_probability(d))
end

@doc "

Compute the mean by numeric integration, given that the event happens.
"
mean(d::_NumericMoments) = _replayed(_plain_mean, d)
_plain_mean(d) = _moment(d, zero(float(minimum(d))), 1)

@doc "

Compute the variance by numeric integration, given that the event happens.
"
var(d::_NumericMoments) = _replayed(_plain_var, d)
_plain_var(d) = _moment(d, _plain_mean(d), 2)

function mean(d::_DiscreteModified)
    grid = _discrete_grid(d)
    return sum(grid .* _modified_pmf(d, grid))
end

function var(d::_DiscreteModified)
    grid = _discrete_grid(d)
    pmf = _modified_pmf(d, grid)
    return sum((grid .- sum(grid .* pmf)) .^ 2 .* pmf)
end
