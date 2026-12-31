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
# falls at each break up to `top`, where the mesh stops.
#
# With `falls` on plain numbers this is right for one derivative.
function _moved_breaks(breaks, falls, lo, hi, top, ends, moves)
    moved = zero(float(eltype(breaks)))
    for (b, fall) in zip(breaks, falls)
        at = primal(b)
        primal(lo) <= at <= top || continue
        width = b - at - _edge_at_break(at, lo, hi, ends, moves)
        moved += width * fall * _share_of_fall(at, lo, hi)
    end
    return moved
end

# How far the edge of the mesh at a break has moved already, with an end of the
# range that shares its place or that is close by.
function _edge_at_break(at, lo, hi, ends, moves)
    at == primal(lo) && return lo - at + zero(sum(moves))
    at == primal(hi) && return hi - at + zero(sum(moves))
    return _edge_move(at, ends, moves)
end

# At an end the fall counts half, so that a law and the layer around it can
# share a break. A mesh with no upper end stops by itself, as where a gate
# closes, and there it counts in full.
_share_of_fall(at, lo, hi) = primal(lo) < at < primal(hi) ? 1.0 : 0.5

# The density can be steep or infinite at an end of the support, where one
# height says nothing about what a move of the end does. So such an end takes
# the edges next to it along, and any other end has a term instead. This gives
# the last edge that moves with the start, and the first that moves with the
# end. A hazard always `starts` where its mesh does. Works on primal values and
# is marked inactive as the mesh is.
function _moving_edges(
        dist, lo, hi, top, starts = primal(lo) == primal(minimum(dist))
    )
    from, to = primal(lo), primal(hi)
    reach = (top - from) / 100
    stops = to == top && to == primal(maximum(dist))
    return starts ? from + reach : oftype(reach, -Inf),
        stops ? top - reach : oftype(reach, Inf)
end
function _moves(lo, hi)
    return lo - primal(lo), isfinite(primal(hi)) ? hi - primal(hi) : zero(hi)
end
function _edge_move(edge, (below, above), (start, stop))
    edge <= below && return start + zero(stop)
    edge >= above && return stop + zero(start)
    return zero(start + stop)
end

# The rule on one segment of a mesh whose edges move. Each case has a call of
# its own, so that the types of the edges are known, and so that Enzyme does not
# differentiate in an edge that stays.
function _moving_segment(
        rule::F, args, (a, b), (below, above), (start, stop), xk, wk
    ) where {F}
    b <= below && return rule(args..., a + start, b + start, xk, wk)
    a >= above && return rule(args..., a + stop, b + stop, xk, wk)
    if a <= below
        b >= above && return rule(args..., a + start, b + stop, xk, wk)
        return rule(args..., a + start, b, xk, wk)
    end
    b >= above && return rule(args..., a, b + stop, xk, wk)
    return rule(args..., a, b, xk, wk)
end

# Work on primal values, and marked inactive as the mesh is. Breaks in the same
# place share the fall between them, so it counts once when they move together.
# Two steps give the limit, which is zero at a corner, however steep.
function _falls(f, breaks, lo::T, hi::T) where {T}
    step = _beside(lo, hi)
    across(b, step) = f(b - step) - f(b + step)
    return T[
        lo <= b <= hi ?
            _finite(2across(b, step / 2) - across(b, step)) /
            count(==(b), breaks) : zero(T) for b in breaks
    ]
end

# Where to read the height of the integrand at an end `t` of the range: just
# inside a break or a point mass.
function _end_place(dist, t, other)
    any(b -> primal(b) == t, density_breaks(dist)) ||
        return _off_point_mass(dist, t, other)
    return t < other ? t + _beside(t, other) : t - _beside(other, t)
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
    from = isfinite(minimum(base)) ? T(minimum(base)) : lo
    return _mesh(rule, missed, noise, unique!(sort!(ends)); from)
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
    return (segs, xk, wk, _hazard_at_end(d_p, m_p, xf_p), knots)
end

# The modified hazard at the end `x`, for the term of an end that moves. An end
# of the support has none, as the mesh moves with it.
function _hazard_at_end(d_p, m, x::T) where {T}
    base = get_dist(d_p)
    x < maximum(base) || return zero(T)
    height = T(primal(_mod_hazard(d_p, _end_place(base, x, m))))
    return isfinite(height) ? height : zero(height)
end

# The modified cumulative hazard H*(x) = ∫ₘˣ h*(u) du, summed over the planned
# segments, with a term for how far `x` moves. A `Dual` has terms that are right
# for a second derivative too (see `_live_mesh`).
function _cumhazard(d::Modified, x::Real)
    base = get_dist(d)
    _starts_late(base) || return _cumhazard_from(d, x, float(minimum(base)))
    start = _late_start(base)
    before = _hazard_before(d, min(float(x), start))
    return x > start ? before + _cumhazard_from(d, x, start) : before
end

# Whether some of the hazard is closer to the start than a mesh can get. With no
# lower end the start is infinitely far away. Where the density is infinite at
# the start, some of the mass is closer to it than a floating point number can
# be, unless the start is zero, where numbers are dense enough.
function _starts_late(dist)
    dist_p = primal_distribution(dist)
    lo = minimum(dist_p)
    return !isfinite(lo) || !iszero(lo) && pdf(dist_p, lo) == Inf
end

# So the mesh starts a little later, and moves with the start of the support.
function _late_start(dist)
    lo = float(minimum(dist))
    isfinite(primal(lo)) || return _low_end(dist)
    return lo + sqrt(eps(typeof(primal(lo)))) * abs(primal(lo))
end
_low_end(dist) = float(_event_quantile(primal_distribution(dist), _LOW_TAIL))
const _LOW_TAIL = 1.0e-12

# The modified hazard up to `t`, at or before that start. The base's own is
# known from its survival, and so little time or hazard is left there that the
# effect at one point does for it all. With no lower end only the log link gets
# here: an added hazard would have no start.
function _hazard_before(d::Modified, t)
    base = get_dist(d)
    H = -logccdf_ad_safe(base, t)
    primal(H) > 0 || return zero(H)
    d.link === LogLink && return H * exp(_effect_at(d.effect, t))
    return H + (_mod_hazard(d, t) - _base_hazard(base, t)) * (t - minimum(base))
end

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
    segs, xk, wk, hx_p, knots = _integral_plan(d, m_p, xf_p)
    ends = _moving_edges(get_dist(d), m_raw, xf_raw, xf_p, true)
    moves = _moves(m_raw, xf_raw)
    if _is_live(Base.promote_op(_mod_hazard, typeof(d), typeof(xf_raw)))
        return _live_mesh(
            u -> _mod_hazard(d, u), get_dist(d), m_raw, xf_raw, segs, ends,
            moves, xk, wk
        ) + sum(
            _knot_terms(d, knots, _beside(m_p, xf_p), ends, moves);
            init = zero(m_p)
        )
    end
    total = _moving_segment(
        _kronrod_segment, (d,), segs[1], ends, moves, xk, wk
    )
    for idx in 2:length(segs)
        total += _moving_segment(
            _kronrod_segment, (d,), segs[idx], ends, moves, xk, wk
        )
    end
    total += (xf_raw - xf_p) * hx_p
    breaks = density_breaks(get_dist(d))
    isempty(breaks) && return total
    return total +
        _moved_breaks(
        breaks, _hazard_falls(d, m_p, xf_p), m_raw, xf_raw, xf_p, ends, moves
    )
end

# A clamped hazard is zero at a knot, so moving the knot adds nothing to the
# first derivative. Where it leaves the edge of the mesh, it adds a triangle to
# the second.
function _knot_terms(d::Modified, knots, step, ends, moves)
    return map(knots) do k
        knot, slope = _live_knot(d, k, step)
        width = knot - k - _edge_move(k, ends, moves)
        abs(slope) * width^2 / 2
    end
end

# The knot `k` of `d` with its derivatives, and how steeply the hazard crosses
# zero there.
function _live_knot(d, k, step)
    miss(k, d) = -_raw_mod_hazard(d, k)
    slope = primal(miss(k - step, d) - miss(k + step, d)) / 2step
    usable = isfinite(slope) && !iszero(slope)
    by = usable ? slope : oftype(slope, Inf)
    return root_with_derivatives(miss, k, by, d), usable ? slope : zero(slope)
end

# The cumulative hazard at each of `xs`. One mesh runs to the furthest point
# and has an edge at every point, so each value is a running total along it.
function _cumhazards(d::Modified, xs)
    base = get_dist(d)
    _starts_late(base) || return _cumhazards_from(d, xs, float(minimum(base)))
    start = _late_start(base)
    H = _cumhazards_from(d, xs, start)
    for i in eachindex(H)
        H[i] += _hazard_before(d, min(float(xs[i]), start))
    end
    return H
end

function _cumhazards_from(d::Modified, xs, m)
    top = float(maximum(get_dist(d)))
    segs, xk, wk, below, hxs_p, knots = _batch_plan(
        d, primal(m), map(primal, xs), primal(top)
    )
    isempty(segs) && return map(x -> _cumhazard_from(d, x, m), xs)
    stop = last(segs[end])
    ends = _moving_edges(get_dist(d), m, stop, stop, true)
    moves = _moves(m, top)
    if _is_live(Base.promote_op(_mod_hazard, typeof(d), eltype(xs)))
        return _live_cumhazards(
            d, xs, m, top, segs, ends, moves, below, knots, xk, wk
        )
    end
    total = _moving_segment(
        _kronrod_segment, (d,), segs[1], ends, moves, xk, wk
    )
    totals = [zero(total), total]
    for idx in 2:length(segs)
        total += _moving_segment(
            _kronrod_segment, (d,), segs[idx], ends, moves, xk, wk
        )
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
        # The points are edges too, and may have moved with an end.
        if below[i] > 0 && isfinite(x)
            x_p = primal(x)
            out[i] += (x - x_p - _edge_move(x_p, ends, moves)) * hxs_p[i]
            isempty(breaks) ||
                (
                out[i] += _moved_breaks(
                    breaks, falls, m, x, x_p, ends, moves
                )
            )
        end
    end
    return out
end

# The same with the terms of `_live_mesh`. The points share the mesh, so each
# has a term for its own move, with the hazard read half way along it.
function _live_cumhazards(
        d::Modified, xs, m, top, segs, ends, moves, below, knots, xk, wk
    )
    base, m_p = get_dist(d), primal(m)
    hazard(u) = _mod_hazard(d, u)
    parts = map(segs) do seg
        _moving_segment(_kronrod, (hazard,), seg, ends, moves, xk, wk)
    end
    totals = cumsum(parts)
    terms = _knot_terms(d, knots, _beside(m_p, last(segs[end])), ends, moves)
    return map(xs, below) do x_raw, i
        x = clamp(float(x_raw), m, top)
        x_p = primal(x)
        i > 0 && isfinite(x_p) || return zero(totals[1] + (x - x_p))
        # The points are edges too, and may have moved with an end.
        edge = x_p + _edge_move(x_p, ends, moves)
        passed = sum(terms[knots .< x_p]; init = zero(x_p))
        totals[i] + _live_end(hazard, base, edge, x, m_p) + passed +
            _live_breaks(hazard, base, m, x, x_p, ends, moves)
    end
end

# The segments up to the furthest of `xs`, split at every point, how many lie
# below each point, and the hazard at each point.
function _batch_plan(d::Modified, m_p::T, xs, top_p) where {T}
    d_p = primal_distribution(d)
    base = get_dist(d_p)
    points = map(x -> T(clamp(x, m_p, top_p)), xs)
    edges = unique!(sort!(filter(t -> m_p < t < Inf, points)))
    segs = Tuple{T, T}[]
    xk, wk, _ = cachedrule(T, 7)
    knots = T[]
    if !isempty(edges)
        whole, _, _, _, knots = _integral_plan(d, m_p, last(edges))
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
        m_p < t < Inf ? _hazard_at_end(d_p, m_p, t) : zero(T)
    end
    return segs, xk, wk, below, hxs_p, knots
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
# error in this one matters. Segments shrink towards `from`.
function _mesh(
        rule, missed, noise, ends::Vector{T}, known = false; from = first(ends)
    ) where {T}
    segs = Tuple{T, T}[]
    ends = _spaced(ends)
    pending = [
        (a, b, rule(a, b), T(Inf), T(Inf), 0)
            for (a, b) in zip(ends, ends[2:end])
    ]
    total = sum(seg -> abs(seg[3][1]), pending) + known
    while !isempty(pending)
        a, b, (whole, change), last_change, last_gap, shared = pop!(pending)
        mid = _split_point(a, b, from)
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
        splits = _has_inside(a, mid) && _has_inside(mid, b)
        if settled || !isfinite(whole) || !splits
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

# A segment needs a number inside it, as a density can be infinite at an end.
_has_inside(a, b) = nextfloat(a) < b
# `ends` in order, without those too close to the one before or to the last.
function _spaced(ends)
    spaced = [first(ends)]
    for t in ends[2:(end - 1)]
        _has_inside(last(spaced), t) && _has_inside(t, last(ends)) &&
            push!(spaced, t)
    end
    return push!(spaced, last(ends))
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
# by a backend around it, and has these, with `f` read half way along each move.
function _live_mesh(f::F, dist, lo, hi, segs, ends, moves, xk, wk) where {F}
    from, to, top = primal(lo), primal(hi), maximum(last, segs)
    total = sum(segs) do seg
        _moving_segment(_kronrod, (f,), seg, ends, moves, xk, wk)
    end
    edge(t) = t + _edge_move(t, ends, moves)
    isfinite(to) && (total += _live_end(f, dist, edge(to), hi, from))
    total -= _live_end(f, dist, edge(from), lo, top)
    return total + _live_breaks(f, dist, lo, hi, top, ends, moves)
end

# What an end that moved from `edge` to `t` takes in, where `other` is the other
# end of the range.
function _live_end(f::F, dist, edge, t, other) where {F}
    width, at = t - edge, primal(t)
    at_end = at == primal(minimum(dist)) || at == primal(maximum(dist))
    at_end && return zero(width)
    height = f(_end_place(dist, at, other) + (t - at) - width / 2)
    return width * (isfinite(primal(height)) ? height : zero(height))
end

function _live_breaks(f::F, dist, lo, hi, top, ends, moves) where {F}
    breaks, from = density_breaks(dist), primal(lo)
    step = _beside(from, top)
    return sum(breaks; init = zero(from)) do b
        at = primal(b)
        moved = _edge_at_break(at, lo, hi, ends, moves)
        width = b - at - moved
        from <= at <= top || return zero(width)
        middle = at + moved + width / 2
        fall = f(middle - step) - f(middle + step)
        shared = count(c -> primal(c) == at, breaks)
        isfinite(primal(fall)) || return zero(width * fall)
        return width * fall * _share_of_fall(at, lo, hi) / shared
    end
end
# A density can be a plain number at some points only, such as where it is zero.
# Not for a type that Julia cannot work out, where the plain terms do.
function _is_live(::Type{T}) where {T}
    T isa Union && return _is_live(T.a) || _is_live(T.b)
    return isconcretetype(T) && !(T <: AbstractFloat)
end

# The same integral over a planned mesh, with a first-order term for an active
# `lo` or `hi` inside the support.
#
# `W` is there for speed: Julia does not specialise on a function that is only
# passed on.
function _mesh_integral(dist, w::W, lo, hi) where {W}
    lo_p, hi_p = promote(float(primal(lo)), float(primal(hi)))
    dist_p = primal_distribution(dist)
    w_p = _primal_weight(w)
    segs, xk, wk = _integral_plan(dist_p, w_p, lo_p, hi_p)
    top = maximum(last, segs)
    ends, moves = _moving_edges(dist, lo, hi, top), _moves(lo, hi)
    T = promote_type(typeof(lo), typeof(hi))
    if _is_live(Base.promote_op(_density, typeof(dist), W, T))
        return _live_mesh(
            t -> _density(dist, w, t), dist, lo, hi, segs, ends, moves, xk, wk
        )
    end
    total = _moving_segment(
        _kronrod_weighted, (dist, w), segs[1], ends, moves, xk, wk
    )
    for idx in 2:length(segs)
        total += _moving_segment(
            _kronrod_weighted, (dist, w), segs[idx], ends, moves, xk, wk
        )
    end
    breaks = density_breaks(dist)
    if !isempty(breaks)
        falls = _density_falls(dist, w, lo_p, top)
        total += _moved_breaks(breaks, falls, lo, hi, top, ends, moves)
    end
    from, to = _end_densities(dist, w, lo_p, hi_p)
    return total + (isfinite(hi_p) ? hi - hi_p : zero(hi)) * to -
        (lo - lo_p) * from
end

# The integrand at each end of the range that is inside the support, on primal
# values.
function _end_densities(dist, w, lo, hi)
    dist_p, w_p = primal_distribution(dist), _primal_weight(w)
    height(t, other) =
        _boundary_density(dist_p, w_p, _end_place(dist_p, t, other))
    return lo > minimum(dist_p) ? height(lo, hi) : zero(lo),
        hi < maximum(dist_p) ? height(hi, lo) : zero(hi)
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
