# Where a sum in ConvolvedDistributions places the panels of its integral over a
# law here. Its default asks for one quantile at a time, and each is a search
# over a `cdf` that is itself an integral. One pass over the mesh of that
# integral gives the mass at every edge, and a few steps inside a segment do the
# rest. The points need not be exact.
#
# They carry no derivative. A function given to a wrapper can hold a number that
# does, which the caller cannot see, so what it returns is made plain here.

function panel_points(
        d::Union{Tilted, TimeThinned{<:Any, <:_Callable}}, levels::Tuple
    )
    dist, w = _moment_base(d)
    isempty(_point_places(dist)) || return _searched_points(d, levels)
    lo, hi = _finite_minimum(dist), float(maximum(dist))
    segs, xk, wk = _integral_plan(dist, w, lo, hi)
    density(t) = primal(_density(dist, w, t))
    return _points_from_mesh(density, sort(segs), xk, wk) do total
        # From the end that is nearer, as a small difference of masses near one
        # is lost to rounding.
        map(levels) do p
            p <= 0.5 ? (p * total, true) : ((1 - p) * total, false)
        end
    end
end

function panel_points(
        d::Union{_NumericModified, _IdentityModified}, levels::Tuple
    )
    base = get_dist(d)
    lowered = !(d isa _IdentityModified) || d.effect < 0
    lowered && isempty(_point_places(base)) ||
        return _searched_points(d, levels)
    # The mass of the events that happen, on the scale of a cumulative hazard.
    targets = map(
        let mass = primal(occurrence_probability(d))
            p -> -log1p(-p * mass)
        end, levels
    )
    lo = float(minimum(base))
    isfinite(lo) || (lo = _low_end(base))
    hi = _hazard_reaches(d, lo, last(targets))
    segs, xk, wk = _integral_plan(d, lo, hi)
    hazard(t) = primal(_mod_hazard(d, t))
    return _points_from_mesh(hazard, sort(segs), xk, wk) do total
        map(target -> (min(target, total), true), targets)
    end
end

_searched_points(d, levels) = invoke(panel_points, Tuple{Any, Tuple}, d, levels)

# A point where the cumulative hazard has passed `target`, or the end.
function _hazard_reaches(d, lo, target)
    base = get_dist(d)
    top = float(maximum(base))
    isfinite(top) && return top
    hi = _event_quantile(base, 0.99)
    for _ in 1:200
        _cumhazard(d, hi) < target || break
        hi = lo + 2 * (hi - lo)
    end
    return hi
end

# The points where the integral of `f` over sorted `segs` reaches what `wanted`
# gives for its total: pairs of an amount and whether it counts from below.
function _points_from_mesh(wanted::W, f::F, segs, xk, wk) where {W, F}
    parts = [_kronrod(f, a, b, xk, wk) for (a, b) in segs]
    below = cumsum(parts)
    above = reverse(cumsum(reverse(parts)))
    lo, hi = first(first(segs)), last(last(segs))
    return map(wanted(last(below))) do (amount, from_below)
        if from_below
            i = min(searchsortedfirst(below, amount), length(segs))
            rest = amount - (i == 1 ? zero(amount) : below[i - 1])
        else
            i = max(searchsortedlast(above, amount; rev = true), 1)
            rest = amount - (i == length(segs) ? zero(amount) : above[i + 1])
        end
        _point_inside(f, segs[i], rest, parts[i], from_below, (lo, hi), xk, wk)
    end
end

# The point in a segment with `rest` of `f` between it and one side. Newton
# steps, kept within what is known to hold it.
function _point_inside(
        f::F, (a, b), rest, part, from_below, (lo, hi), xk, wk
    ) where {F}
    left, right = a, b
    share = clamp(rest / part, 0.001, 0.999)
    x = a + (b - a) * (from_below ? share : 1 - share)
    for _ in 1:50
        found = from_below ? _kronrod(f, a, x, xk, wk) :
            _kronrod(f, x, b, xk, wk)
        short = found < rest
        short == from_below ? (left = x) : (right = x)
        step = (rest - found) / f(x)
        next = from_below ? x + step : x - step
        left < next < right || (next = (left + right) / 2)
        done = abs(next - x) <= 1.0e-3 * min(next - lo, hi - next)
        x = next
        done && break
    end
    return x
end
