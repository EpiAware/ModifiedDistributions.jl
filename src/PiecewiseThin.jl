# A detection probability that is constant between breakpoints: the event at
# `t` is observed with probability `probabilities[i]` when `t` falls in the
# `i`-th segment. The mass and the cdf of the thinned law then follow from the
# base cdf at the breakpoints, so they are exact, need no quadrature and stay
# differentiable in the breaks and the probabilities.

@doc raw"

A detection probability that is constant on each segment between breakpoints.

The segments are `[-Inf, breaks[1])`, `[breaks[1], breaks[2])`, ...,
`[breaks[end], Inf)`, as for a [`piecewise_effect`](@ref), and segment `i` has
probability `probabilities[i]`.
Calling it at `t` gives the probability of the segment `t` falls in.

Build a thinned law from it with [`thin`](@ref)`(dist, breaks, probabilities)`.

# Fields
- `breaks`: strictly increasing breakpoints on the base's time axis.
- `probabilities`: one more entry than `breaks`, each in ``[0, 1]``.
"
struct PiecewiseProbability{
        TB <: AbstractVector{<:Real}, TP <: AbstractVector{<:Real},
    }
    "Strictly increasing breakpoints on the base's time axis."
    breaks::TB
    "One more entry than `breaks`: the probability on each segment."
    probabilities::TP

    function PiecewiseProbability(
            breaks::TB, probabilities::TP
        ) where {TB <: AbstractVector{<:Real}, TP <: AbstractVector{<:Real}}
        length(probabilities) == length(breaks) + 1 || throw(
            ArgumentError(
                "a piecewise thin needs one more probability than " *
                    "breakpoints; got $(length(breaks)) breaks and " *
                    "$(length(probabilities)) probabilities"
            )
        )
        issorted(breaks; lt = <=) || throw(
            ArgumentError(
                "piecewise thin breakpoints must be strictly increasing; " *
                    "got $(breaks)"
            )
        )
        all(p -> zero(p) <= p <= one(p), probabilities) || throw(
            ArgumentError(
                "piecewise thin probabilities must lie in [0, 1]; " *
                    "got $(probabilities)"
            )
        )
        held = _own(breaks), _own(probabilities)
        return new{map(typeof, held)...}(held...)
    end
end

# Kept as steps, so the primal law has the exact mass and `cdf` too.
function primal(f::PiecewiseProbability)
    return PiecewiseProbability(
        map(primal, f.breaks), map(primal, f.probabilities)
    )
end

function (f::PiecewiseProbability)(t::Real)
    return f.probabilities[_piecewise_segment(f.breaks, t)]
end

@doc "

Thin a distribution by a detection probability that is constant between
breakpoints.

`thin(d, breaks, probabilities)` gives a defective law with density
`p(t) * pdf(d, t)`, where `p` is `probabilities[i]` on the `i`-th segment (see
[`PiecewiseProbability`](@ref)).
The mass, `cdf` and `ccdf` are exact.
The breaks and the probabilities are parameters, so a fit can estimate them.

# Arguments
- `d`: a continuous distribution.
- `breaks`: strictly increasing breakpoints.
- `probabilities`: one more entry than `breaks`, each in ``[0, 1]``.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = thin(Exponential(2.0), [1.0], [0.2, 0.8])
round(occurrence_probability(d); digits = 4)

# output

0.5639
```

See also: [`TimeThinned`](@ref)
"
function thin(
        dist, breaks::AbstractVector{<:Real},
        probabilities::AbstractVector{<:Real}
    )
    return TimeThinned(dist, PiecewiseProbability(breaks, probabilities))
end

# The number type of a distribution's parameters, so a result keeps a dual or
# tracked type that the time `t` alone does not carry.
_param_type(x::Number) = typeof(float(x))
_param_type(x::AbstractArray{<:Number}) = typeof(float(zero(eltype(x))))
function _param_type(x::Tuple)
    return isempty(x) ? Float64 : promote_type(map(_param_type, x)...)
end
_param_type(_) = Float64

# The base cdf and ccdf with the support edges taken as exact, so an edge is
# never evaluated, and with one result type so the sums below stay stable. A
# base that may never happen stops short of one.
function _base_cdf(dist, t)
    T = promote_type(typeof(float(t)), _param_type(params(dist)))
    t <= minimum(dist) && return zero(T)
    t >= maximum(dist) && return convert(T, occurrence_probability(dist))
    return convert(T, cdf_ad_safe(dist, t))
end

function _base_ccdf(dist, t)
    T = promote_type(typeof(float(t)), _param_type(params(dist)))
    t <= minimum(dist) && return one(T)
    t >= maximum(dist) && return convert(T, 1 - occurrence_probability(dist))
    return convert(T, ccdf_ad_safe(dist, t))
end

# Segment `i` of `n` runs from `_seg_lo` to `_seg_hi`.
_seg_lo(dist, breaks, i) = i == 1 ? minimum(dist) : breaks[i - 1]
_seg_hi(dist, breaks, i, n) = i == n ? maximum(dist) : breaks[i]

# A point mass on a break belongs to the segment that starts there, but a
# difference of the cdf puts it in the segment before. This is what moving the
# masses in `(lo, hi]` adds to the weighted sum. A mass where the support starts
# is in the right segment already.
function _move_break_masses(dist, f, w, lo, hi)
    p, b = f.probabilities, f.breaks
    total = zero(float(lo) * one(safe_partype(dist)) * zero(eltype(p)))
    for at in _point_places(dist)
        primal(max(lo, minimum(dist))) < primal(at) <= primal(hi) || continue
        for j in eachindex(b)
            primal(b[j]) == primal(at) || continue
            total += (p[j + 1] - p[j]) * w(at) * pdf(dist, at)
        end
    end
    return total
end

function _numeric_timethin_mass(dist, f::PiecewiseProbability)
    p = f.probabilities
    b = f.breaks
    n = length(p)
    mass = sum(1:n) do i
        a = _seg_lo(dist, b, i)
        c = _seg_hi(dist, b, i, n)
        return p[i] * (_base_cdf(dist, c) - _base_cdf(dist, a))
    end
    return mass +
        _move_break_masses(dist, f, one, minimum(dist), maximum(dist))
end

const _PiecewiseThinned = TimeThinned{<:Any, <:PiecewiseProbability}

function _numeric_timethin_cdf(d::_PiecewiseThinned, x::Real)
    p = d.prob.probabilities
    b = d.prob.breaks
    n = length(p)
    total = sum(1:n) do i
        a = _seg_lo(d.dist, b, i)
        c = max(a, min(_seg_hi(d.dist, b, i, n), x))
        return p[i] * (_base_cdf(d.dist, c) - _base_cdf(d.dist, a))
    end
    return total + _move_break_masses(d.dist, d.prob, one, minimum(d), x)
end

function _numeric_timethin_ccdf(d::_PiecewiseThinned, x::Real)
    p = d.prob.probabilities
    b = d.prob.breaks
    n = length(p)
    observed = sum(1:n) do i
        a = max(_seg_lo(d.dist, b, i), x)
        c = max(a, _seg_hi(d.dist, b, i, n))
        return p[i] * (_base_ccdf(d.dist, a) - _base_ccdf(d.dist, c))
    end
    moved = _move_break_masses(d.dist, d.prob, one, x, maximum(d))
    return 1 - d.mass + observed + moved
end
