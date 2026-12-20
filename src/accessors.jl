# Public field accessors for the modifier payloads.
#
# `get_dist` (get_dist.jl) exposes the inner distribution every modifier
# wraps; these expose the modification data each leaf carries — the affine
# pair, the likelihood weight, the hazard effect/link, and the forward op. A
# downstream package (notably ComposedDistributions' modifier extension, which
# peels and rebuilds leaves) reads these instead of reaching struct fields, so
# a field rename here does not silently break it. The `get_` prefix
# mirrors `get_dist`; the names avoid the constructor verbs (`affine`,
# `weight`, `thin`, `cumulative`, `modify`). Public but not exported, matching
# the wrapper types (see public.jl).

@doc "

Return the multiplicative scale of an [`Affine`](@ref) distribution.

The positive factor `scale` in `Y = scale * X + shift`.

# Arguments
- `d`: an [`Affine`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = affine(LogNormal(1.5, 0.5); scale = 2.0, shift = 1.0)
ModifiedDistributions.get_scale(d)

# output

2.0
```

# See also
- [`get_shift`](@ref): the additive shift.
"
get_scale(d::Affine) = d.scale

@doc "

Return the additive shift of an [`Affine`](@ref) distribution.

The offset `shift` in `Y = scale * X + shift`.

# Arguments
- `d`: an [`Affine`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = affine(LogNormal(1.5, 0.5); scale = 2.0, shift = 1.0)
ModifiedDistributions.get_shift(d)

# output

1.0
```

# See also
- [`get_scale`](@ref): the multiplicative scale.
"
get_shift(d::Affine) = d.shift

@doc "

Return the likelihood weight of a [`Weighted`](@ref) distribution.

The weight the wrapper applies to `logpdf`. It is a real value, or `missing`
when the weight is supplied at observation time (see [`weight`](@ref)).

# Arguments
- `d`: a [`Weighted`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = weight(Normal(2.0, 1.0), 10.0)
ModifiedDistributions.get_weight(d)

# output

10.0
```
"
get_weight(d::Weighted) = d.weight

@doc "

Return the hazard effect of a [`Modified`](@ref) distribution.

The hazard modification on the link scale (see [`modify`](@ref)). It is a
scalar, a callable `effect(t)`, or a per-bin vector for a discrete base,
returned as stored.

# Arguments
- `d`: a [`Modified`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = modify(LogNormal(1.5, 0.5), -log(2.0); link = log)
round(ModifiedDistributions.get_effect(d); digits = 4)

# output

-0.6931
```

# See also
- [`get_link`](@ref): the hazard link.
"
get_effect(d::Modified) = d.effect

@doc "

Return the hazard link of a [`Modified`](@ref) distribution.

The [`HazardLink`](@ref) pairing the link `g` with its inverse (see
[`modify`](@ref)).

# Arguments
- `d`: a [`Modified`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = modify(LogNormal(1.5, 0.5), 0.2; link = identity)
ModifiedDistributions.get_link(d)

# output

IdentityLink
```

# See also
- [`get_effect`](@ref): the hazard effect.
"
get_link(d::Modified) = d.link

@doc "

Return the breakpoints of a piecewise effect.

For a [`gate`](@ref) the breakpoints are the window, `[opens, closes]`.
They are strictly increasing; the [`PiecewiseEffect`](@ref) constructor
rejects anything else.

# Arguments
- `d`: a [`Modified`](@ref) distribution with a [`piecewise_effect`](@ref), or a
  [`TimeThinned`](@ref) law with piecewise probabilities.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

ModifiedDistributions.get_breaks(gate(Weibull(1.5, 2.0), 1.0, 3.0))

# output

2-element Vector{Float64}:
 1.0
 3.0
```

# See also
- [`get_multipliers`](@ref): the multiplier of each segment.
- [`with_effect`](@ref): rebuild with new breakpoints.
"
get_breaks(d::Modified{<:Any, <:PiecewiseEffect}) = d.effect.breaks
get_breaks(d::TimeThinned{<:Any, <:PiecewiseProbability}) = d.prob.breaks

@doc "

Return the hazard multiplier of each segment of a piecewise effect.

There is one more multiplier than breakpoints.
A fitted multiplier stays positive; the [`PiecewiseEffect`](@ref) constructor
rejects a negative one, and a [`gate`](@ref) uses `0`, `1`, `0`.

# Arguments
- `d`: a [`Modified`](@ref) distribution with a [`piecewise_effect`](@ref).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = modify(Weibull(1.5, 2.0),
    piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5]))
ModifiedDistributions.get_multipliers(d)

# output

3-element Vector{Float64}:
 1.0
 2.0
 0.5
```

# See also
- [`get_breaks`](@ref): the breakpoints.
- [`with_effect`](@ref): rebuild with new multipliers.
"
get_multipliers(d::Modified{<:Any, <:PiecewiseEffect}) = d.effect.multipliers

@doc raw"""

Rebuild a [`Modified`](@ref) distribution with a new effect.

The base and the link stay as they are, so a fit can replace the effect
parameters alone.
A function effect is not fittable: it carries no parameters, so its
parameters cannot be read or replaced; build a [`piecewise_effect`](@ref) or
a scalar effect instead.

# Arguments
- `d`: a [`Modified`](@ref) distribution.
- `effect`: the new effect, of any kind [`modify`](@ref) accepts.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = gate(Weibull(1.5, 2.0), 1.0, 3.0)
d2 = ModifiedDistributions.with_effect(
    d, piecewise_effect(; breaks = [1.0, 4.0], multipliers = [0.0, 1.0, 0.0])
)
ModifiedDistributions.get_breaks(d2)

# output

2-element Vector{Float64}:
 1.0
 4.0
```

# See also
- [`get_effect`](@ref), [`get_breaks`](@ref), [`get_multipliers`](@ref): read the effect.
"""
with_effect(d::Modified, effect) = modify(d.dist, effect; link = d.link)

@doc "

Re-origin a piecewise effect from calendar time to time since an origin.

A [`piecewise_effect`](@ref) is written on calendar time.
A delay is measured from its origin, so an origin at calendar time `s` needs
the breakpoints moved back by `s`.
Breakpoints at or before `s` are dropped, so the shifted effect starts from
the multiplier in force at `s`.
`s = 0` returns an equal effect.

# Arguments
- `effect`: a [`PiecewiseEffect`](@ref) on calendar time.
- `s`: the calendar time of the origin, at least zero.

# Examples
```jldoctest
using ModifiedDistributions

e = piecewise_effect(; breaks = [4.0, 6.0], multipliers = [1.0, 2.0, 0.5])
shifted = ModifiedDistributions.shift_effect(e, 5.0)
(shifted.breaks, shifted.multipliers)

# output

([1.0], [2.0, 0.5])
```

# See also
- [`piecewise_effect`](@ref): build the effect.
- [`with_effect`](@ref): rebuild a modified law with the shifted effect.
"
function shift_effect(effect::PiecewiseEffect, s::Real)
    s >= zero(s) ||
        throw(DomainError(s, "shift_effect needs an origin `s` >= 0"))
    n = count(<=(s), effect.breaks)
    return PiecewiseEffect(
        effect.breaks[(n + 1):end] .- s, effect.multipliers[(n + 1):end]
    )
end

@doc "

Return the forward op of a [`Transformed`](@ref) distribution.

The op applied to a downstream count series. For a [`series_transform`](@ref) it
is the callable `series -> series` you passed; [`thin`](@ref) and
[`cumulative`](@ref) carry ops of their own, read through
[`get_factor`](@ref) and [`thin_factors`](@ref).

# Arguments
- `d`: a [`Transformed`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

f = series -> 2.0 .* series
d = series_transform(Gamma(2.0, 1.0), f)
ModifiedDistributions.get_op(d) === f

# output

true
```

# See also
- [`get_factor`](@ref): the thin factor of a [`Transformed`](@ref).
"
get_op(d::Transformed) = d.op

@doc raw"""

Return the thin factor of a [`Transformed`](@ref) distribution whose outermost
layer is a [`thin`](@ref), and `nothing` when it is not.

Only the outermost layer is read: `get_factor(thin(thin(d, 0.4), 0.7))` is
`0.7`, and a `cumulative` over a `thin` gives `nothing`. Use
[`thin_factors`](@ref) for every layer.

# Arguments
- `d`: a [`Transformed`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = thin(LogNormal(1.5, 0.5), 0.3)
(ModifiedDistributions.get_factor(d), ModifiedDistributions.get_factor(cumulative(d)))

# output

(0.3, nothing)
```

# See also
- [`thin_factors`](@ref): the thin factors of every layer, outermost first.
- [`get_op`](@ref): the forward op of a [`Transformed`](@ref).
"""
get_factor(d::Transformed{<:Any, <:ThinOp}) = d.op.factor
get_factor(::Transformed) = nothing

@doc "

Return the detection probability function of a [`TimeThinned`](@ref)
distribution.

The function `p(t)` giving the probability that an event at time `t` is
observed.

# Arguments
- `d`: a [`TimeThinned`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions, QuadGK

d = thin(Exponential(2.0), t -> 0.5)
ModifiedDistributions.get_prob(d)(3.0)

# output

0.5
```

# See also
- [`get_dist`](@ref): the base distribution.
"
get_prob(d::TimeThinned) = d.prob

@doc raw"""

Return the tilt rate of a [`Tilted`](@ref) distribution.

# Arguments
- `d`: a [`Tilted`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

ModifiedDistributions.get_rate(ModifiedDistributions.Tilted(Gamma(2.0, 1.0), 0.2))

# output

0.2
```

# See also
- [`tilt`](@ref): build the tilted distribution.
"""
get_rate(d::Tilted) = d.rate
