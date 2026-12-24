# The logit link pair for `LogitLink`. A hazard that has saturated to exactly 0
# or 1 maps to a large finite logit rather than an infinite one, which keeps the
# `+ effect` and its gradient finite.
function _logit(p::Real)
    T = float(typeof(primal(p)))
    return _log_odds(clamp(p, floatmin(T), prevfloat(one(T))))
end
# `logit` written out, because Enzyme gives the function itself an infinite
# derivative near zero.
_log_odds(p::Real) = logit(p)
@inline _log_odds(p::AbstractFloat) = log(p / (one(p) - p))

# A derivative squares what it is divided by, so the `exp` in there is never
# large. A number on a tape can change sign when used again, and has a rule.
@inline function _logistic(x::Real)
    _off_tape(typeof(x)) || return logistic(x)
    if x < 0
        small = exp(x)
        return small / (one(small) + small)
    end
    return inv(one(x) + exp(-x))
end

# The unclamped logit, used only where `LogitLink` is applied to a continuous
# base's hazard (the numeric cumulative-hazard path). There the hazard is a
# rate in [0, ∞), not a probability, so a value outside (0, 1) is genuinely
# out of domain and must throw rather than silently pin to the same saturated
# constant `_logit` would return.
function _logit_strict(p::Real)
    0 <= primal(p) <= 1 || isnan(p) || _throw_no_logit(primal(p))
    return log(p) - log1p(-p)
end
@noinline function _throw_no_logit(hazard)
    throw(
        DomainError(
            hazard,
            "the logit link needs a hazard between 0 and 1, and the hazard " *
                "of this law goes outside that; use the log or identity link"
        )
    )
end

@doc """

A link for the hazard modification carried by a [`Modified`](@ref)
distribution.

The modification acts on the hazard through the link `g`,

```math
h^{*}(t) = g^{-1}\\!\\big(g(h(t)) + \\text{effect}\\big),
```

so `log` gives proportional hazards and `identity` gives additive hazards. A
`HazardLink` pairs the link `g` with its inverse `invlink` (`g⁻¹`); the three
named links ([`LogLink`](@ref), [`IdentityLink`](@ref), [`LogitLink`](@ref))
are built-in, and any invertible callable can be wrapped with
[`hazard_link`](@ref). The log and identity links have analytic forms; a
general link is integrated numerically.

# See also
- [`modify`](@ref): the verb that builds a [`Modified`](@ref) distribution.
"""
struct HazardLink{G, GI}
    "The link `g` mapping a hazard onto the modification scale."
    g::G
    "The inverse link `g⁻¹` mapping back to a hazard."
    invlink::GI
end

@doc """
    LogLink

The log link (proportional hazards): `g = log`, `g⁻¹ = exp`.

`LogLink` scales the survival function, ``S^{*} = S^{e^{\\beta}}``, the
proportional-hazards form, and is the default link of [`modify`](@ref).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# Proportional-hazards modification of an Exponential delay.
modify(Exponential(1.0), 0.5; link = ModifiedDistributions.LogLink)

# output

Modified distribution
Parameters:
  dist   = Exponential(1.0)
  effect = 0.5
  link   = LogLink
```

# See also
- [`modify`](@ref): the verb that consumes a link.
- [`HazardLink`](@ref): the underlying link type.
"""
const LogLink = HazardLink(log, exp)

@doc """
    IdentityLink

The identity link (additive hazards): `g = g⁻¹ = identity`.

`IdentityLink` adds to the cumulative hazard from the support minimum `m`,
``S^{*}(t) = S(t)\\,e^{-\\beta (t - m)}``, the additive-hazards form. A
non-negative effect uses that closed form over the support of the base, and
adds nothing past its end; a negative effect can push the
hazard below zero, so the model is the clamped hazard
``h^{*}(t) = \\max(h(t) + \\beta, 0)`` and the survival is reconstructed
exactly from the base's cumulative hazard between the clamp knots (no
quadrature). A finite lower support bound `m` is required either way (see
[`modify`](@ref)).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# Additive-hazards modification of an Exponential delay.
modify(Exponential(1.0), 0.5; link = ModifiedDistributions.IdentityLink)

# output

Modified distribution
Parameters:
  dist   = Exponential(1.0)
  effect = 0.5
  link   = IdentityLink
```

# See also
- [`modify`](@ref): the verb that consumes a link.
- [`HazardLink`](@ref): the underlying link type.
"""
const IdentityLink = HazardLink(identity, identity)

@doc """
    LogitLink

The logit link (discrete-time reporting hazard): `g = logit`, `g⁻¹ = logistic`.

`LogitLink` pairs the logit with its logistic inverse, the link for a
discrete-time reporting hazard on a discrete base with a per-bin effect vector,
where each bin's hazard is a probability in `(0, 1)`. On a continuous base the
hazard is a rate that can exceed one, where the logit is not meaningful; the
rate links [`LogLink`](@ref) and [`IdentityLink`](@ref) (or a custom
[`hazard_link`](@ref)) are the continuous-base choices.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# A discrete-time reporting-hazard modification through LogitLink: a per-bin
# effect vector reshapes a discrete delay's hazard.
grid = collect(0:4)
base = DiscreteNonParametric(grid, fill(0.2, 5))
modify(base, fill(0.3, 5); link = ModifiedDistributions.LogitLink)

# output

Modified distribution
Parameters:
  dist   = DiscreteNonParametric([0, 1, 2, 3, 4], [0.2, 0.2, 0.2, 0.2, 0.2])
  effect = [0.3, 0.3, 0.3, 0.3, 0.3]
  link   = LogitLink
```

# See also
- [`modify`](@ref): the verb that consumes a link.
- [`HazardLink`](@ref): the underlying link type.
"""
const LogitLink = HazardLink(_logit, _logistic)

# Show the named links compactly rather than dumping the wrapped functions.
function Base.show(io::IO, l::HazardLink)
    name = l === LogLink ? "LogLink" :
        l === IdentityLink ? "IdentityLink" :
        l === LogitLink ? "LogitLink" :
        "HazardLink($(l.g), $(l.invlink))"
    print(io, name)
    return nothing
end

@doc "

Wrap a link and its inverse as a [`HazardLink`](@ref).

The link `g` maps a hazard onto the scale the additive `effect` acts on, and
`invlink` maps back. Use the built-in [`LogLink`](@ref) or
[`IdentityLink`](@ref) for the analytic choices; this constructor is for a
user-supplied invertible callable, whose cumulative hazard is integrated
numerically.

On a continuous base the hazard is a rate in `[0, ∞)`, so `g` must accept that
whole range: a rate link (like `log`) works, but a probability link whose
domain is `(0, 1)` (logit, cloglog) errors where the base hazard exceeds one.
The cloglog example below is a valid rate transform only on a base whose hazard
stays below one.

# Arguments
- `g`: the link function `g`.
- `invlink`: the inverse link `g⁻¹`.

# Examples
```jldoctest
using ModifiedDistributions

# A complementary-log-log link.
cloglog = ModifiedDistributions.hazard_link(
    h -> log(-log1p(-h)), x -> -expm1(-exp(x)))
round(cloglog.invlink(cloglog.g(0.3)); digits = 6)

# output

0.3
```

# See also
- [`modify`](@ref): the verb that consumes a link.
"
hazard_link(g, invlink) = HazardLink(g, invlink)

# Normalise a user-facing `link` argument to a `HazardLink`. The functions
# `log`, `identity` and `logit` map onto the named links; a `HazardLink` (from
# `hazard_link`) flows through. Nothing else is a link.
_as_hazard_link(l::HazardLink) = l
_as_hazard_link(::typeof(log)) = LogLink
_as_hazard_link(::typeof(identity)) = IdentityLink
_as_hazard_link(::typeof(logit)) = LogitLink
function _as_hazard_link(l)
    throw(
        ArgumentError(
            "unknown link $(l); use `log`, `identity`, `logit` or " *
                "`hazard_link(g, invlink)`"
        )
    )
end

@doc raw"""

A piecewise-constant proportional-hazards multiplier, for [`modify`](@ref)
under the log link.

Breaks the base hazard's time axis at `breaks` (strictly increasing) into
`length(breaks) + 1` half-open segments `[m, breaks[1])`,
`[breaks[1], breaks[2])`, …, `[breaks[end], ∞)` — a breakpoint value itself
belongs to the segment it OPENS, matching a right-continuous step function
(the segment strictly below a breakpoint uses the earlier multiplier, the
segment starting AT the breakpoint uses the next one). Segment `i`'s hazard
is `multipliers[i]` times the base hazard, giving a closed-form cumulative
hazard (a sum of base log-survival differences). A zero multiplier switches a segment's hazard off
entirely; a trailing zero multiplier (as [`gate`](@ref) builds) leaves a
sub-stochastic (defective) law, queryable through [`occurrence_probability`](@ref)/
[`is_defective`](@ref).

# Arguments
- `breaks`: strictly increasing breakpoints on the base's time axis.
- `multipliers`: one more entry than `breaks`, each a non-negative
  proportional-hazards multiplier for its segment.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# Hazard multiplier 1 before t=1, 2 on [1, 3), 0.5 from t=3 onward.
piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5])

# output

ModifiedDistributions.PiecewiseEffect{Vector{Float64}, Vector{Float64}}([1.0, 3.0], [1.0, 2.0, 0.5])
```

# See also
- [`modify`](@ref): the verb `piecewise_effect` is an `effect` argument to.
- [`gate`](@ref): the finite-window special case (a defective law).
"""
struct PiecewiseEffect{
        TB <: AbstractVector{<:Real},
        TM <: AbstractVector{<:Real},
    }
    "Strictly increasing breakpoints on the base's time axis."
    breaks::TB
    "One more entry than `breaks`: each segment's non-negative hazard
    multiplier, in segment order."
    multipliers::TM

    function PiecewiseEffect(
            breaks::TB,
            multipliers::TM
        ) where {
            TB <: AbstractVector{<:Real}, TM <: AbstractVector{<:Real},
        }
        length(multipliers) == length(breaks) + 1 ||
            throw(
            ArgumentError(
                "piecewise_effect needs one more multiplier than " *
                    "breakpoints " *
                    "(length(multipliers) == length(breaks) + 1); " *
                    "got $(length(breaks)) breaks and $(length(multipliers)) " *
                    "multipliers"
            )
        )
        issorted(breaks; lt = <=) ||
            throw(
            ArgumentError(
                "piecewise_effect breakpoints must be strictly increasing; " *
                    "got $(breaks)"
            )
        )
        # On plain values: a dual number at zero can compare as less than zero.
        all(m -> primal(m) >= 0, multipliers) ||
            throw(
            ArgumentError(
                "piecewise_effect multipliers must be non-negative (a " *
                    "proportional-hazards multiplier); got $(multipliers)"
            )
        )
        held = _own(breaks), _own(multipliers)
        return new{map(typeof, held)...}(held...)
    end
end

# Multipliers that are part of the shape of a law and not parameters, as those
# of a `gate`. The type says so, because a fitted multiplier can be zero too.
struct _Held <: AbstractVector{Float64}
    values::Vector{Float64}
end
Base.size(h::_Held) = size(h.values)
Base.@propagate_inbounds Base.getindex(h::_Held, i::Int) = h.values[i]
Base.getindex(h::_Held, r::AbstractUnitRange{Int}) = _Held(h.values[r])
_own(h::_Held) = _Held(copy(h.values))

_has_held(effect::PiecewiseEffect) = effect.multipliers isa _Held

@doc "

Build a [`PiecewiseEffect`](@ref): a piecewise-constant proportional-hazards
multiplier, for [`modify`](@ref) under the log link.

# Keyword Arguments
- `breaks`: strictly increasing breakpoints on the base's time axis.
- `multipliers`: one more entry than `breaks`, each a non-negative
  hazard multiplier for its segment.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = modify(Weibull(1.5, 2.0),
    piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5]);
    link = ModifiedDistributions.LogLink)
round(logpdf(d, 1.5); digits = 4)

# output

-0.6839
```

# See also
- [`gate`](@ref): the finite-window special case (a defective law).
"
@inline function piecewise_effect(;
        breaks::AbstractVector{<:Real}, multipliers::AbstractVector{<:Real}
    )
    return PiecewiseEffect(breaks, multipliers)
end

@doc """

A distribution whose hazard is modified through a link.

`Modified` carries a base distribution `dist`, a hazard `effect` and a
[`HazardLink`](@ref) `link`, and lazily instantiates the modified hazard

```math
h^{*}(t) = g^{-1}\\!\\big(g(h(t)) + \\text{effect}(t)\\big)
```

in `logpdf`/`cdf`/`ccdf`/`rand`, where `g` is the link and
`h(t) = f(t)/S(t)` the base hazard. The modification is never materialised
eagerly, so a `Modified` composes with everything that consumes a
`UnivariateDistribution`.

The `effect` is a scalar, a callable `effect(t)`, or a per-bin
`AbstractVector`, and the evaluation path is chosen by dispatch on the base and
the link:

- continuous base, [`LogLink`](@ref) with a scalar effect: analytic
  proportional hazards, ``S^{*} = S^{e^{\\beta}}``;
- continuous base, [`IdentityLink`](@ref) with a scalar effect and a finite
  lower support bound `m`: analytic additive hazards. A non-negative effect
  uses ``S^{*}(t) = S(t)\\,e^{-\\beta (t - m)}`` up to the end of the support,
  where the added hazard stops; a negative effect uses the
  clamped hazard ``h^{*}(t) = \\max(h(t) + \\beta, 0)``, whose cumulative
  hazard is summed exactly from the base's own cumulative hazard between the
  clamp knots (no quadrature);
- discrete base, per-bin vector effect: exact per-bin PMF reconstruction
  through the discrete-time reporting hazard, for any link;
- continuous base, [`LogLink`](@ref) with a [`PiecewiseEffect`](@ref)
  ([`piecewise_effect`](@ref)/[`gate`](@ref)): a piecewise-constant
  proportional-hazards multiplier, analytic (a sum of base log-survival
  differences, no quadrature); a trailing zero multiplier (`gate`) leaves a
  deliberately defective law;
- continuous base, callable `effect(t)` (any link) or a scalar effect under a
  general link: the modified cumulative hazard
  ``H^{*}(t) = \\int_m^t \\max(g^{-1}(g(h(u)) + \\text{effect}(u)), 0)\\,du``
  has no closed form and is integrated numerically.

Every link works on a *discrete* base through the per-bin reconstruction.

# Fields
- `dist`: the base distribution whose hazard is modified.
- `effect`: the hazard modification (a scalar, a callable `effect(t)`, or a
  per-bin vector for a discrete base).
- `link`: the hazard link `g` and its inverse.
- `starts`: for a piecewise effect, the hazard and the log survival at the start
  of each segment, so that scoring a point does not add them up again.
  Nothing for any other effect.

# See also
- [`modify`](@ref): the constructor verb.
"""
struct Modified{
        D, E, L <: HazardLink,
        S <: ValueSupport, C,
    } <: AbstractModifiedDistribution{Univariate, S}
    "The base distribution whose hazard is modified."
    dist::D
    "The hazard modification effect (a scalar, a callable `effect(t)`, or a
    per-bin vector for a discrete base)."
    effect::E
    "The hazard link `g` and its inverse."
    link::L
    "What each segment of a piecewise effect starts from, or nothing."
    starts::C

    function Modified(
            dist::D, effect::E,
            link::L
        ) where {D, E, L <: HazardLink}
        _check_base_dist(dist)
        _check_unweighted(dist)
        S = _value_support(D)
        S === Continuous || S === Discrete || throw(
            ArgumentError(
                "`modify` requires a base distribution with concrete " *
                    "`Continuous` or `Discrete` `value_support` " *
                    "(got `$S` for `$(D)`). " *
                    "For censored or discretised distributions whose " *
                    "`value_support` is abstract (e.g. `IntervalCensored`), " *
                    "apply `modify` before interval censoring."
            )
        )
        effect isa AbstractVector && isempty(effect) && throw(
            ArgumentError(
                "the vector of effects is empty; give one effect for each bin"
            )
        )
        discrete = S === Discrete
        # The final bin takes every event not yet reported, so there is no room
        # for one that never happens.
        discrete && _may_not_occur(D) && throw(
            ArgumentError(
                "a discrete law that may not occur cannot be modified; " *
                    "modify the law first and thin the result"
            )
        )
        if effect isa AbstractVector
            discrete || throw(
                ArgumentError(
                    "a per-bin vector effect requires a discrete base " *
                        "distribution; use a scalar or callable effect on a " *
                        "continuous base"
                )
            )
        elseif discrete
            throw(
                ArgumentError(
                    "a discrete base distribution requires a per-bin vector " *
                        "effect (the discrete-time reporting-hazard path); a " *
                        "scalar or callable effect modifies a continuous base"
                )
            )
        elseif effect isa PiecewiseEffect
            # A piecewise-constant multiplier is a proportional-hazards
            # concept (segment i scales the WHOLE base hazard by
            # multipliers[i]); it only pairs with the log link, where that
            # closed form holds.
            L === typeof(LogLink) ||
                throw(
                ArgumentError(
                    "a PiecewiseEffect (piecewise_effect/gate) is a " *
                        "proportional-hazards multiplier and only pairs with " *
                        "the log link; got link = $(link)"
                )
            )
        elseif !(effect isa Real || effect isa Function)
            throw(
                ArgumentError(
                    "a continuous base distribution needs a scalar `Real` " *
                        "effect or a callable `effect(t)`; " *
                        "got effect::$(typeof(effect))"
                )
            )
        elseif L !== typeof(LogLink)
            # An added hazard accrues from the start of the support. The log
            # link scales the base's own hazard, which fades out on its own.
            isfinite(minimum(dist)) || throw(
                ArgumentError(
                    "a hazard link other than `log` needs a base with a " *
                        "finite lower support bound; $(nameof(typeof(dist))) " *
                        "has none"
                )
            )
        end
        # Anything else on a continuous base — a callable time-varying effect
        # (any link), or a scalar effect under a general link (neither log nor
        # identity) — takes the numeric cumulative-hazard path.
        base, held = _own(dist), _own(effect)
        starts = _segment_starts(base, held)
        return new{D, typeof(held), L, S, typeof(starts)}(
            base, held, link, starts
        )
    end

    # With the start of each segment known, and the rest checked before.
    function Modified(
            dist::D, effect::E, link::L, starts::C
        ) where {D, E, L <: HazardLink, C}
        return new{D, E, L, _value_support(D), C}(dist, effect, link, starts)
    end
end

@doc """

Modify the hazard of a distribution through a link.

`modify(d, effect; link = log)` returns a [`Modified`](@ref) distribution
whose hazard is ``h^{*}(t) = g^{-1}(g(h(t)) + \\text{effect}(t))``, where `g` is
the `link` (`log` for proportional hazards, `identity` for additive hazards).
The support stays that of `d`: an added hazard stops at its end, so a base
that may never happen can still never happen.
The modification is instantiated lazily, so the result composes everywhere a
`UnivariateDistribution` does.

The `effect` widens beyond a scalar: it is a scalar, a callable `effect(t)`, or
a per-bin `AbstractVector` (a time-varying hazard). The evaluation path is
chosen by dispatch:

- a scalar effect on a continuous base with the `log` link (or the `identity`
  link) uses a closed form. The identity link accepts a *negative* effect too,
  modelling the clamped hazard ``\\max(h(t) + \\beta, 0)`` whose survival is
  reconstructed exactly from the base cumulative hazard (no quadrature); it
  needs a base with a finite lower support bound `m`;
- a per-bin vector effect requires a discrete base and reshapes each delay
  bin's reporting hazard on the link scale, reconstructing the PMF exactly, for
  any link (including `logit` or a custom `hazard_link`).
  An effect that takes the hazard of a bin outside 0 to 1 is a `DomainError`,
  or `-Inf` from `logpdf`; the `logit` link rules this out;
- a callable `effect(t)` on a continuous base (any link), or a scalar effect
  under a general link, has no closed form, so its cumulative hazard is
  integrated numerically. A feature of `effect` much narrower than the spread
  of the base can be missed, so use [`piecewise_effect`](@ref) for a short
  window.

With the `log` link the density at the end of a bounded support is zero for an
effect above zero and infinite for one below, so a record at a truncation bound
has a `logpdf` of `-Inf` or `Inf`. An added hazard keeps it finite.

A vector of points shares its work, so score many points in one call.

A general link (a custom [`hazard_link`](@ref)) on a continuous base takes the
same numeric path. The `logit` link is a probability link for a discrete base;
on a continuous base, whose hazard is a rate that can exceed one, use a rate
link (`log`, `identity`, or a custom `hazard_link`).

# Arguments
- `d`: the base distribution (continuous for a scalar/callable effect, discrete
  for a per-bin vector effect).
- `effect`: the hazard modification — a scalar, a callable `effect(t)`, or a
  per-bin vector on a discrete base.

# Keyword Arguments
- `link`: the hazard link. The functions `log` (default), `identity` and
  `logit` (from LogExpFunctions.jl), or a [`HazardLink`](@ref) from
  [`hazard_link`](@ref).

# Examples
```jldoctest
using ModifiedDistributions, Distributions
using LogExpFunctions: logit

# Proportional hazards: halve the hazard of a LogNormal delay.
d = modify(LogNormal(1.5, 0.5), -log(2.0); link = log)
round(ccdf(d, 2.0); digits = 4)

# Additive hazards: a constant extra hazard (a negative effect is allowed too).
da = modify(LogNormal(1.5, 0.5), 0.2; link = identity)
round(cdf(da, 2.0); digits = 4)

# Discrete-time reporting hazard: a per-bin effect vector on a discrete delay.
grid = collect(0:4)
base = DiscreteNonParametric(grid, fill(0.2, 5))
dr = modify(base, [0.4, 0.2, 0.0, -0.2, 0.0]; link = logit)
round(sum(pdf(dr, Float64(b)) for b in grid); digits = 4)

# output

1.0
```

# See also
- [`Modified`](@ref): the wrapped type.
- [`hazard_link`](@ref): wrap a custom link pair.
"""
function modify(dist, effect; link = log)
    return Modified(dist, effect, _as_hazard_link(link))
end

@doc raw"""

Gate a distribution to a finite window: the event can only occur in
`[opens, closes]`, and never occurs outside it.

A [`piecewise_effect`](@ref) special case (breaks at `opens`/`closes`,
multipliers `0`/`1`/`0` under the log link): the hazard is off before
`opens` (survival stays at one), the base hazard runs unmodified inside the
window, and it switches off again at `closes` (survival flattens there
forever). The multipliers are fixed, so only the window can be fitted. Use a
`piecewise_effect` to fit a multiplier. The flattened residual survival is the
probability the event never occurs, making the result a deliberately
sub-stochastic (defective) law: query it with
[`occurrence_probability`](@ref)/[`is_defective`](@ref), the same accessor any
other defective wrapper reads through.

# Arguments
- `dist`: the base distribution to gate.
- `opens`: the window's opening time (the event cannot occur before this).
- `closes`: the window's closing time (the event never occurs after this).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

g = gate(Weibull(1.5, 2.0), 1.0, 3.0)
(is_defective(g), round(occurrence_probability(g); digits = 4))

# output

(true, 0.7732)
```

# See also
- [`piecewise_effect`](@ref): the general piecewise-constant multiplier.
- [`occurrence_probability`](@ref), [`is_defective`](@ref): query the residual mass.
"""
function gate(dist, opens::Real, closes::Real)
    opens < closes ||
        throw(
        ArgumentError(
            "gate needs opens < closes; got opens = $(opens), " *
                "closes = $(closes)"
        )
    )
    effect = piecewise_effect(;
        breaks = [opens, closes], multipliers = _Held([0.0, 1.0, 0.0])
    )
    return modify(dist, effect; link = LogLink)
end

# Parameter extraction: inner params followed by the hazard effect. A scalar
# effect is one parameter and a per-bin vector effect is one vector parameter,
# as `DiscreteNonParametric` returns its probabilities, so the tuple type does
# not depend on the number of bins. A callable carries no numeric parameters,
# and a `PiecewiseEffect` is read through `get_breaks`/`get_multipliers` and
# rebuilt with `with_effect`, because the zero and one multipliers of a `gate`
# are structure rather than parameters.
params(d::Modified) = (params(d.dist)..., _effect_params(d.effect)...)

_effect_params(::Union{_Callable, PiecewiseEffect}) = ()
_effect_params(effect) = (effect,)

# Hazard modification of a continuous base never changes the support, so element
# type, support bounds and membership all delegate to the base distribution.
_own_partype(d::Modified) = _effect_partype(d.effect)
_effect_partype(effect::Real) = typeof(effect)
_effect_partype(effect::AbstractVector) = eltype(effect)
function _effect_partype(effect::PiecewiseEffect)
    return promote_type(eltype(effect.breaks), eltype(effect.multipliers))
end
# The number type a callable effect returns. It is inferred and not evaluated,
# because a reverse-mode backend would record the call.
function _effect_partype(effect)
    T = Base.promote_op(effect, Float64)
    return T <: Real && isconcretetype(T) ? T : Union{}
end

Base.eltype(::Type{<:Modified{D}}) where {D} = _dist_eltype(D)
minimum(d::Modified) = minimum(d.dist)
maximum(d::Modified) = maximum(d.dist)
insupport(d::Modified, x::Real) = _insupport(d.dist, x)

# Show a Modified compactly: base, link, and the scalar effect when there is
# one (a callable or vector effect is left off to keep the line readable).
function Base.show(io::IO, ::MIME"text/plain", d::Modified)
    # As Distributions prints a law, without the totals that follow from it.
    print(io, "Modified distribution\nParameters:")
    for name in (:dist, :effect, :link)
        print(io, "\n  ", rpad(name, 6), " = ")
        show(io, getfield(d, name))
    end
    return nothing
end
function Base.show(io::IO, d::Modified)
    if d.effect isa Real
        print(io, "Modified(", d.dist, ", ", d.effect, "; link=", d.link, ")")
    else
        print(io, "Modified(", d.dist, "; link=", d.link, ")")
    end
    return nothing
end

# ============================================================================
# Continuous, log link: analytic proportional hazards (scalar effect)
# ============================================================================
#
# With β the effect and θ = exp(β), the modified survival is S^θ:
# logS* = θ logS, H* = θ H, h* = θ h, so
#   logpdf* = log h* + logS* = log θ + log h + θ logS
#           = β + (logpdf - logccdf) + θ logccdf
#           = β + logpdf + (θ - 1) logccdf.
# quantile inverts F*(t) = p: S(t)^θ = 1 - p, t = quantile(d, 1 - (1-p)^{1/θ});
# rand inverts S*(t) = U the same way.

const _LogModified{D} = Modified{D, <:Real, typeof(LogLink), Continuous}

@doc "

Compute the log survival function on the proportional-hazards path.

See also: [`ccdf`](@ref), [`logpdf`](@ref)
"
function logccdf(d::_LogModified, x::Real)
    _none_left(d.dist, x) && return oftype(float(x), -Inf)
    θ = exp(d.effect)
    return θ * logccdf_ad_safe(d.dist, x)
end

@doc "

Compute the log probability density on the proportional-hazards path.

See also: [`pdf`](@ref), [`ccdf`](@ref)
"
function logpdf(d::_LogModified, x::Real)
    return _replayed(_plain_logpdf, d, x)
end

function _plain_logpdf(d::_LogModified, x::Real)
    insupport(d, x) || return oftype(float(x), -Inf)
    _is_point_mass(d.dist, x) && return _point_logpdf(d, x)
    β = d.effect
    θ = exp(β)
    lp = β + logpdf(d.dist, x)
    # Far out both terms are infinite, with opposite signs when θ < 1.
    lp == -Inf && return lp
    _spent(d.dist, x) && return _logpdf_at_end(d, x)
    return lp + (θ - one(θ)) * logccdf_ad_safe(d.dist, x)
end

@doc "

Compute the quantile by closed-form inversion of the modified survival.

See also: [`cdf`](@ref), `invlogccdf`
"
function quantile(d::_LogModified, p::Real)
    _check_quantile_arg(p)
    return invlogccdf(d, log1p(-p))
end

@doc "

Compute the inverse log complementary cumulative distribution function on the
proportional-hazards path (`log S*(t) = θ log S(t)`).

See also: [`logccdf`](@ref), [`quantile`](@ref)
"
function invlogccdf(d::_LogModified, lp::Real)
    return _replayed(_plain_invlogccdf, d, lp)
end

function _plain_invlogccdf(d::_LogModified, lp::Real)
    _check_invlogccdf_arg(lp)
    lp == zero(lp) && return float(minimum(d))
    isinf(lp) && return float(maximum(d))
    θ = exp(d.effect)
    return _invlogccdf(d.dist, lp / θ)
end

@doc "

Generate a random sample by hazard inversion of the modified survival.

See also: `invlogccdf`, [`quantile`](@ref)
"
function Base.rand(rng::AbstractRNG, d::_LogModified)
    return _rand_occurrence(rng, d, occurrence_probability(d))
end
function Base.rand(rng::AbstractRNG, d::_LogModified, n::Int)
    return _rand_batch(rng, d, n)
end

# ============================================================================
# Continuous, identity link: analytic additive hazards (scalar effect)
# ============================================================================
#
# With β >= 0 the effect, the additive hazard is h*(t) = h(t) + β for t in the
# support. The extra hazard accrues from the support minimum m (finite by
# construction), so for t > m
#   H*(t) = H(t) + β (t - m),  S*(t) = S(t) exp(-β (t - m)),
#   logpdf* = log(f(t) + β S(t)) - β (t - m).
# For β < 0 the raw hazard h(t) + β can dip below zero, so the model is the
# clamped additive hazard h*(t) = max(h(t) + β, 0). Its cumulative hazard
#   H*(t) = ∫ₘᵗ max(h(u) + β, 0) du
# is summed EXACTLY, with no quadrature, from the base's own cumulative hazard:
# on any active panel [a, b] where h(u) + β >= 0, ∫(h(u) + β) du equals
#   (H(b) - H(a)) + β (b - a) = (logccdf(a) - logccdf(b)) + β (b - a),
# since ∫ h du = ΔH = -Δ logccdf. The clamp knots (where h(u) = -β) partition
# [m, t] into clamped (contribution 0) and active panels. Clamping away early
# hazard can leave a base with a non-monotone hazard sub-stochastic (the law is
# defective), which `quantile` guards.

const _IdentityModified = Modified{
    <:Any, <:Real, typeof(IdentityLink), Continuous,
}

# Whether `u` is the start of the support and the density is zero there. A log
# density of `-Inf` has no derivative, so it is asked for on primal values.
function _starts_empty(dist, u)
    primal(u) == primal(minimum(dist)) || return false
    return logpdf(primal_distribution(dist), primal(u)) == -Inf
end

# The base hazard h(u) = f(u)/S(u) = exp(logpdf - logccdf). A numerically
# exhausted survival (logccdf = -Inf at/above an upper support edge) saturates
# the hazard to +Inf rather than producing a NaN from -Inf - (-Inf).
function _base_hazard(dist, u)
    _starts_empty(dist, u) && return zero(float(u) * one(safe_partype(dist)))
    logS = logccdf_ad_safe(dist, u)
    float_input = safe_partype(dist) <: AbstractFloat && u isa AbstractFloat
    if !isfinite(logS) && float_input
        # Guard deep-tail underflow when `logccdf_ad_safe` hits -Inf before
        # `Distributions.logccdf` does (a general fallback for leaves whose
        # AD-safe survival underflows early).
        logS = logccdf(dist, u)
    end
    isfinite(logS) || return oftype(logS, Inf)
    return exp(logpdf(dist, u) - logS)
end

function _base_loghazard(dist, u)
    logS = logccdf_ad_safe(dist, u)
    isfinite(logS) || return oftype(float(u), Inf)
    return logpdf(dist, u) - logS
end

# The hazard modification at `u`: a scalar effect broadcast over time, or a
# callable evaluated at `u`.
_effect_at(effect, u) = effect isa _Callable ? effect(u) : effect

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
    link = d.link
    h = _base_hazard(d.dist, u)
    g = link === LogitLink ? _logit_strict : link.g
    return link.invlink(g(h) + _effect_at(d.effect, u))
end

# The modified hazard h*(u) = max(g⁻¹(g(h(u)) + effect(u)), 0), clamped at zero
# so a rate stays non-negative under any link (an additive effect pushing the
# hazard negative is the canonical case).
function _mod_hazard(d::Modified, u)
    raw = _raw_mod_hazard(d, u)
    return max(raw, zero(raw))
end


# `invlogccdf` of an inner leaf. Distributions defines it only for
# `UnivariateDistribution`, so a duck-typed leaf (no supertype) falls back to
# its `quantile` via `invlogccdf(d, lp) == quantile(d, 1 - exp(lp))`. The
# native `invlogccdf` of several families (e.g. `LogNormal`, through
# StatsFuns' `norminvlogccdf`) converts its argument to `Float64`, which
# rejects AD number types, so non-plain-float arguments take the same
# `quantile` route.
_is_plain_float(::Type{T}) where {T} = T <: Union{Float16, Float32, Float64}
function _invlogccdf(d::Distributions.UnivariateDistribution, lp::Real)
    return if _is_plain_float(typeof(lp)) &&
            _is_plain_float(Distributions.partype(d))
        invlogccdf(d, lp)
    else
        quantile_ad_safe(d, -expm1(lp))
    end
end
_invlogccdf(d, lp::Real) = quantile(d, -expm1(lp))

# These families invert through special functions with no derivative. The root
# is found on plain numbers and two Newton steps on the log survival carry the
# derivatives, as `quantile_ad_safe` does for a probability. The barrier keeps
# Enzyme from compiling the solve.
const _SpecialInverse = Union{
    Gamma, Beta, Distributions.Erlang, Distributions.InverseGamma,
    Distributions.Chi, Distributions.Chisq, Distributions.BetaPrime,
    Distributions.FDist, Distributions.TDist,
}
function _invlogccdf(d::_SpecialInverse, lp::Real)
    T = promote_type(float(safe_partype(d)), typeof(float(lp)))
    lp0 = primal(lp)
    solve = nondifferentiable(() -> invlogccdf(primal_distribution(d), lp0))
    x = convert(T, Base.inferencebarrier(solve)())::T
    lower, upper = primal(minimum(d)), primal(maximum(d))
    lower < primal(x) < upper || return x
    for _ in 1:2
        logS = logccdf_ad_safe(d, x)
        moved = x + (logS - lp) * exp(logS - logpdf(d, x))
        lower < primal(moved) < upper || return x
        x = moved
    end
    return x
end

function _check_quantile_arg(p::Real)
    zero(p) <= p <= one(p) ||
        throw(DomainError(p, "quantile requires p in [0, 1]"))
    return nothing
end

function _check_invlogccdf_arg(lp::Real)
    lp <= zero(lp) ||
        throw(DomainError(lp, "invlogccdf requires lp in (-Inf, 0]"))
    return nothing
end

function _defective_law_error(
        d::Modified, val::Real, target_desc::AbstractString
    )
    kind = d.link === IdentityLink && d.effect isa Real ?
        "this negative additive effect and base" :
        "this effect and base"
    return DomainError(
        val,
        "the modified law is defective (sub-stochastic) for $(kind): " *
            "$(target_desc). Clamping the hazard can leave a base with a " *
            "non-monotone hazard integrating to less than one."
    )
end

# Quantile of a `Modified` law by bracketing its `cdf` (ConvolvedDistributions'
# `cdf_bracket_quantile`). A `p` above the total mass has no quantile: the
# bracket never reaches it, so the cdf at the returned point stays below `p`
# and an error is thrown.
function _cdf_quantile(d::Modified, p::Real)
    q = _bracketed_quantile(d, p)
    (isfinite(q) && cdf(d, q) >= p - 1.0e-9) || throw(
        DomainError(
            p,
            "the modified law is defective (sub-stochastic) for this effect " *
                "and base: its total probability mass is below $(p), so the " *
                "$(p)-quantile is undefined."
        )
    )
    return q
end

# Inverse log-survival of a `Modified` law by bracketing its `logccdf`
# (ConvolvedDistributions' `cdf_bracket_quantile` with `tail = :logccdf`). A
# log-survival that plateaus above `lp` has no inverse: the bracket never
# reaches it, so the `logccdf` at the returned point stays above `lp` and an
# error is thrown. The tolerance allows for a steep
# survival near a bounded upper edge, where one step in `x` moves `logccdf` by
# far more than rounding.
function _logccdf_quantile(d::Modified, lp::Real)
    x = _bracketed_invlogccdf(d, lp)
    (isfinite(x) && logccdf(d, x) <= lp + 1.0e-6 * max(1, abs(lp))) || throw(
        _defective_law_error(
            d, lp,
            "its log-survival plateaus above $(lp), so invlogccdf is undefined"
        )
    )
    return x
end

# The points between neighbours in `grid` where `f` changes sign, each bisected
# down to a knot: where a clamped rate switches between active and clamped. `f`
# acts on primal values, so a knot carries no derivative. That is correct,
# because the integrand is zero there and moving the boundary adds nothing.
function _scan_crossings(f, grid)
    knots = float(eltype(grid))[]
    for (left, right) in zip(grid, Iterators.drop(grid, 1))
        below = f(left) < 0
        below == (f(right) < 0) && continue
        a, b = left, right
        for _ in 1:60
            mid = (a + b) / 2
            (f(mid) < 0) == below ? (a = mid) : (b = mid)
        end
        push!(knots, (a + b) / 2)
    end
    return knots
end

# The point below which a share `p` of the events that happen fall.
_event_quantile(dist, p) = quantile(dist, p * occurrence_probability(dist))

# The points in `[lo, hi]` where the hazard of `dist` crosses `c`, on primal
# values.
function _hazard_crossings(dist, lo::Real, hi::Real, c::Real)
    dist_p = primal_distribution(dist)
    c_p = primal(c)
    lo_p, hi_p = promote(float(primal(lo)), float(primal(hi)))
    return _mesh_crossings(
        t -> _base_hazard(dist_p, t) - c_p, dist_p, lo_p, hi_p
    )
end

# The points in `[lo, hi]` where `f`, a function of the hazard of `base`,
# changes sign. The scan runs over the nodes of a mesh that finds every peak of
# the hazard, so a narrow one is not stepped over.
function _mesh_crossings(f, base, lo::T, hi::T) where {T}
    lo < hi || return T[]
    xk, wk, wg = cachedrule(T, 7)
    grid = [lo; hi]
    for (a, b) in _hazard_mesh(f, base, [lo, hi], xk, wk, wg), x in xk
        append!(grid, ((a + b) / 2 .+ (x, -x) .* (b - a) ./ 2))
    end
    unique!(sort!(grid))
    # Two crossings between neighbouring nodes show only as a turn towards zero.
    values = f.(grid)
    turns = T[]
    for i in 2:(length(grid) - 1)
        before, here, after = values[i - 1], values[i], values[i + 1]
        (before < 0) == (here < 0) == (after < 0) || continue
        abs(here) < min(abs(before), abs(after)) || continue
        push!(turns, _nearest_zero(f, grid[i - 1], grid[i + 1]))
    end
    return _scan_crossings(f, sort!(append!(grid, turns)))
end

# The point where `f` comes closest to zero between `a` and `b`, or the first
# one found past zero.
function _nearest_zero(f, a, b)
    below = f(a) < 0
    height(t) = below ? -f(t) : f(t)
    for _ in 1:40
        left, right = (2a + b) / 3, (a + 2b) / 3
        height(left) < 0 && return left
        height(right) < 0 && return right
        height(left) < height(right) ? (b = right) : (a = left)
    end
    return (a + b) / 2
end

# The clamp knots below `x`. A heavy tail can lose its hazard far past the bulk
# of the base, so the scan runs all the way.
function _identity_knots(d::_IdentityModified, x)
    return _hazard_crossings(d.dist, float(minimum(d.dist)), x, -d.effect)
end

# The clamped additive cumulative hazard H*(x) = ∫ₘˣ max(h(u) + β, 0) du,
# summed exactly over the active panels between the clamp knots.
# `knots` are those up to `x` or beyond it, when a batch has found them.
function _identity_cumhazard_clamped(
        d::_IdentityModified, x::Real, knots = nothing
    )
    β = d.effect
    m = float(minimum(d.dist))
    xf = float(x)
    # The accumulator promotes the effect (possibly a `Dual`), the query and the
    # base log-survival element types so gradients flow through β and the base.
    T = promote_type(
        typeof(float(β)), typeof(m), typeof(xf),
        float(safe_partype(d.dist))
    )
    _before_start(d.dist, xf, m) && return zero(T)
    start = _is_point_mass(d.dist, m) ? -logccdf_ad_safe(d.dist, m) : zero(T)
    # A point mass is an infinite hazard, which no effect takes away.
    xf > m || return convert(T, start)
    finish = -_end_logccdf(d.dist, xf)
    isfinite(finish) || return convert(T, Inf)
    if _is_point_mass(d.dist, xf)
        xf = oftype(xf, _just_before(d.dist, primal(xf)))
    end
    c = -β
    found = isnothing(knots) ? _identity_knots(d, primal(xf)) : knots
    edges = [m; filter(<(primal(xf)), found); xf]
    H = convert(T, start)
    @inbounds for i in 1:(length(edges) - 1)
        a = edges[i]
        b = edges[i + 1]
        b > a || continue
        # A panel is active when its interior hazard clears the clamp level.
        if _base_hazard(d.dist, (a + b) / 2) >= c
            H += (logccdf_ad_safe(d.dist, a) - logccdf_ad_safe(d.dist, b)) +
                β * (b - a)
        end
    end
    return H + finish
end

@doc "

Compute the log survival function on the additive-hazards path.

See also: [`ccdf`](@ref), [`logpdf`](@ref)
"
function logccdf(d::_IdentityModified, x::Real)
    return _replayed(_plain_logccdf, d, x)
end

function _plain_logccdf(d::_IdentityModified, x::Real, knots = nothing)
    x == Inf && return _logccdf_at_infinity(d)
    β = d.effect
    # Negative effect: the hazard can dip below zero, so the survival is the
    # exponential of the clamped cumulative hazard (which is zero at or below
    # the support minimum).
    β < zero(β) && return -_identity_cumhazard_clamped(d, x, knots)
    # The extra hazard accrues over the support alone.
    m = minimum(d.dist)
    _before_start(d.dist, x, m) && return zero(float(typeof(x)))
    return logccdf_ad_safe(d.dist, x) - β * (min(x, maximum(d.dist)) - m)
end

@doc "

Compute the log probability density on the additive-hazards path.

See also: [`pdf`](@ref), [`ccdf`](@ref)
"
function logpdf(d::_IdentityModified, x::Real)
    return _replayed(_plain_logpdf, d, x)
end

function _plain_logpdf(d::_IdentityModified, x::Real, knots = nothing)
    insupport(d, x) && isfinite(x) || return oftype(float(x), -Inf)
    _is_point_mass(d.dist, x) && return _point_logpdf(d, x)
    β = d.effect
    if β < zero(β)
        _spent(d.dist, x) && return _logpdf_at_end(d, x)
        # Clamped hazard: the density is zero where h(x) + β <= 0, otherwise
        # log h*(x) - H*(x) with the clamped cumulative hazard.
        hstar = _base_hazard(d.dist, x) + β
        hstar > zero(hstar) || return oftype(float(x), -Inf)
        return log(hstar) - _identity_cumhazard_clamped(d, x, knots)
    end
    m = minimum(d.dist)
    # The added hazard is then all there is.
    _starts_empty(d.dist, x) && return log(β) - β * (x - m)
    logf = logpdf(d.dist, x)
    logS = logccdf_ad_safe(d.dist, x)
    # f*(x) = (f(x) + β S(x)) e^{-β (x - m)}, evaluated in log space so an upper
    # support edge (S -> 0, base hazard -> Inf) stays finite instead of Inf-Inf.
    # `log(β)` has no derivative at β = 0, so β stays linear unless S/f would
    # overflow.
    logratio = logS - logf
    logsum = logratio < 700 ? logf + log1p(β * exp(logratio)) :
        logaddexp(logf, log(β) + logS)
    return logsum - β * (x - m)
end

@doc "

Compute the quantile by monotone bisection of the modified CDF.

A non-negative additive effect only speeds events up, so the modified quantile
sits between the support minimum and the base quantile. A negative additive
effect widens the law and can leave it defective (its cdf converges below one);
when the requested `p` exceeds the total mass the quantile is undefined and this
throws a `DomainError`.

See also: [`cdf`](@ref)
"
function quantile(d::_IdentityModified, p::Real)
    return _replayed(_plain_quantile, d, p)
end

function _plain_quantile(d::_IdentityModified, p::Real)
    _check_quantile_arg(p)
    p == zero(p) && return float(minimum(d))
    p == one(p) && return _plain_invlogccdf(d, oftype(float(p), -Inf))
    return _cdf_quantile(d, p)
end

@doc "

Compute the inverse log complementary cumulative distribution function on the
additive-hazards path by bracketing `logccdf`.

See also: [`logccdf`](@ref), [`quantile`](@ref)
"
function invlogccdf(d::_IdentityModified, lp::Real)
    return _replayed(_plain_invlogccdf, d, lp)
end

function _plain_invlogccdf(d::_IdentityModified, lp::Real)
    _check_invlogccdf_arg(lp)
    lp == zero(lp) && return float(minimum(d))
    if isinf(lp)
        d.effect < zero(d.effect) && is_defective(d) && throw(
            _defective_law_error(
                d, lp,
                "its total probability mass is below 1, so -Inf log-survival " *
                    "cannot be reached",
            )
        )
        return float(maximum(d))
    end
    return _logccdf_quantile(d, lp)
end

# ============================================================================
# Continuous, numeric cumulative-hazard path (callable or general-link effect)
# ============================================================================
#
# When the modified cumulative hazard H*(t) = ∫ₘᵗ g⁻¹(g(h(u)) + effect(u)) du
# has no closed form — a callable time-varying `effect(t)` (any link), or a
# scalar effect under a general link (neither log nor identity) — it is
# integrated numerically (see `quadrature.jl`).

# The numeric path covers a continuous base with either a callable effect (any
# link) or a scalar effect under a general link. The two scalar closed-form
# sets (`_LogModified`, `_IdentityModified`) are strictly more specific, so they
# win for the log and identity links; every other continuous case falls here.
const _NumericModified = Union{
    Modified{<:Any, <:_Callable, <:HazardLink, Continuous},
    Modified{<:Any, <:Real, <:HazardLink, Continuous},
}

@doc "

Compute the log survival function on the numeric cumulative-hazard path.

See also: [`ccdf`](@ref), [`logpdf`](@ref)
"
function logccdf(d::_NumericModified, x::Real)
    return _replayed(_plain_logccdf, d, x)
end

function _plain_logccdf(d::_NumericModified, x::Real, cumhaz = nothing)
    x == Inf && return _logccdf_at_infinity(d)
    m = minimum(d.dist)
    _before_start(d.dist, x, m) && return zero(float(typeof(x)))
    return _numeric_logccdf(d, x, cumhaz) + _points_logccdf(d, x, m)
end

@doc "

Compute the log probability density on the numeric cumulative-hazard path.

See also: [`pdf`](@ref), [`ccdf`](@ref)
"
function logpdf(d::_NumericModified, x::Real)
    return _replayed(_plain_logpdf, d, x)
end

function _plain_logpdf(d::_NumericModified, x::Real, cumhaz = nothing)
    insupport(d, x) && isfinite(x) || return oftype(float(x), -Inf)
    _is_point_mass(d.dist, x) && return _point_logpdf(d, x)
    _spent(d.dist, x) && return _logpdf_at_end(d, x)
    return _numeric_logpdf(d, x, cumhaz) +
        _points_logccdf(d, x, minimum(d.dist))
end

# Whether `x` is the end of the support, where the hazard is infinite and
# nothing is left. The survival worked out there can round to more than zero, so
# it does not tell. The density is the limit of their product.
function _spent(dist, x)
    top = primal(maximum(dist))
    primal(x) == top && isfinite(top) || return false
    _may_not_occur(typeof(dist)) || return true
    return !is_defective(primal_distribution(dist))
end

function _logpdf_at_end(d::Modified, x)
    lp = logpdf(d.dist, x)
    isfinite(lp) || return lp
    if d.link === LogLink
        # The density goes as the survival to the power `exp(effect) - 1`.
        effect = primal(_log_effect_at(d.effect, x))
        iszero(effect) || return oftype(lp, -effect * Inf)
    end
    # Carried on from two points inside. An integral over the hazard is less
    # accurate right beside the end.
    base = primal_distribution(d.dist)
    step = 1.0e-5 * (primal(x) - _event_quantile(base, 0.5))
    return 2 * logpdf(d, x - step) - logpdf(d, x - 2 * step)
end
_log_effect_at(effect, x) = _effect_at(effect, x)
function _log_effect_at(effect::PiecewiseEffect, x)
    return log(effect.multipliers[_piecewise_segment(effect.breaks, x)])
end

# What the point masses add to the log survival at `x`. The hazard there is
# infinite: the log link scales it and the identity link leaves it as it is.
function _points_logccdf(d::_NumericModified, x, m)
    isempty(_point_places(d.dist)) && return zero(float(typeof(x)))
    d.link === LogLink || d.link === IdentityLink || throw(
        ArgumentError(
            "a base with a point mass, such as a censored one, can be " *
                "modified with the log or identity link only"
        )
    )
    _none_left(d.dist, x) && return oftype(float(x), -Inf)
    start = _is_point_mass(d.dist, m) ? logccdf_ad_safe(d.dist, m) :
        zero(float(typeof(x)))
    finish = _end_logccdf(d.dist, x)
    d.link === LogLink || return start + finish
    return exp(_effect_at(d.effect, m)) * start +
        exp(_effect_at(d.effect, maximum(d.dist))) * finish
end

# ============================================================================
# Continuous, log link: piecewise-constant proportional-hazards multiplier
# ============================================================================
#
# Segment i (see PiecewiseEffect's docstring for the half-open convention)
# scales the WHOLE base hazard by multipliers[i], so the modified cumulative
# hazard is a sum of base log-survival differences over the segments fully
# below `x`, plus the partial contribution of `x`'s own segment — closed
# form, no quadrature. The number type is that of the base, the breaks and the
# multipliers together, so each of them can be differentiated.

const _PiecewiseModified = Modified{
    <:Any, <:PiecewiseEffect, typeof(LogLink), Continuous,
}

# The segment index (1-based, 1..length(multipliers)) containing `x`, under
# the half-open `[breaks[i-1], breaks[i])` convention: a breakpoint value
# itself belongs to the segment it opens.
function _piecewise_segment(breaks::AbstractVector, x::Real)
    # The default order compares the bits of the numbers, which Enzyme cannot
    # follow for every constant `x`.
    return searchsortedlast(breaks, x; lt = <) + 1
end

# The element type of the base's log survival, without evaluating it at the
# support minimum: a reverse-mode backend records that evaluation even when
# only its type is used, and a family whose derivative is `NaN` at the
# boundary (a `LogNormal`) then poisons the whole gradient.
_survival_type(dist::Distributions.UnivariateDistribution, m) =
    promote_type(typeof(m), Distributions.partype(dist))
_survival_type(dist, m) = typeof(logccdf(dist, m))

# What each segment starts from: the modified cumulative hazard and the log
# survival of the base. They are added up once when the law is built, so scoring
# a point costs the same however many segments there are before it.
struct _SegmentStarts{T}
    cumhaz::Vector{T}
    logS::Vector{T}
end
_segment_starts(dist, effect) = nothing
function _segment_starts(dist, effect::PiecewiseEffect)
    (; breaks, multipliers) = effect
    if _is_settled(dist, breaks) ||
            _off_tape(typeof((dist, breaks, multipliers)))
        return _SegmentStarts(_starts(dist, breaks, multipliers)...)
    end
    held = _replayed(_stacked_starts, dist, breaks, multipliers)
    n = length(multipliers)
    return _SegmentStarts([held[i] for i in 1:n], [held[n + i] for i in 1:n])
end
_stacked_starts(args...) = reduce(vcat, _starts(args...))

function _starts(dist, breaks, multipliers)
    m = float(minimum(dist))
    T = promote_type(
        typeof(m), eltype(multipliers), eltype(breaks), _survival_type(dist, m)
    )
    # The log survival at the support minimum is zero. It is not evaluated
    # there: a `LogNormal` has the right value but a `NaN` derivative. A mass at
    # `m` belongs to the segment that `m` is in.
    cumhaz, logS = zeros(T, length(multipliers)), zeros(T, length(multipliers))
    for i in 2:length(multipliers)
        breaks[i - 1] <= m && continue
        logS[i] = _live_logccdf(T, dist, breaks[i - 1])
        cumhaz[i] = cumhaz[i - 1] +
            _hazard_between(multipliers[i - 1], logS[i - 1], logS[i])
    end
    return cumhaz, logS
end

# The log survival, as a constant where nothing is left: `-Inf` has no
# derivative, and even an unused one spoils a gradient in reverse mode.
function _live_logccdf(::Type{T}, dist, x) where {T}
    past = !_may_not_occur(typeof(dist)) && x >= maximum(dist)
    (past || _none_left(dist, x)) && return T(-Inf)
    return convert(T, logccdf_ad_safe(dist, x))
end

# The hazard `multiplier` adds between two log survivals of the base. None is
# left to add once the survival has reached zero. A multiplier of zero is asked
# about only where zero times infinity would come up, as a fitted one has a
# derivative.
function _hazard_between(multiplier, from::T, to::T) where {T}
    from == -Inf && return zero(T)
    to == -Inf && return primal(multiplier) > 0 ? T(Inf) : zero(T)
    return convert(T, multiplier * (from - to))
end

@doc "

Compute the log survival function on the piecewise-constant
proportional-hazards path.

See also: [`ccdf`](@ref), [`logpdf`](@ref)
"
logccdf(d::_PiecewiseModified, x::Real) = _by_segment(_plain_logccdf, d, x)

function _plain_logccdf(d::_PiecewiseModified, x::Real)
    H = last(_segment_hazard(d, x))
    return zero(H) - H
end

# The segment `x` is in, the log survival of the base there, and the modified
# cumulative hazard up to `x`.
function _segment_hazard(d::_PiecewiseModified, x::Real)
    (; cumhaz, logS) = d.starts
    xf = float(x)
    T = promote_type(typeof(xf), eltype(cumhaz))
    i = _piecewise_segment(d.effect.breaks, xf)
    _before_start(d.dist, xf, minimum(d.dist)) && return i, zero(T), zero(T)
    here = _live_logccdf(T, d.dist, xf)
    added = _hazard_between(d.effect.multipliers[i], convert(T, logS[i]), here)
    return i, here, convert(T, cumhaz[i]) + added
end

@doc "

Compute the log probability density on the piecewise-constant
proportional-hazards path.

See also: [`pdf`](@ref), [`ccdf`](@ref)
"
logpdf(d::_PiecewiseModified, x::Real) = _by_segment(_plain_logpdf, d, x)

function _plain_logpdf(d::_PiecewiseModified, x::Real)
    i, here, H = _segment_hazard(d, x)
    insupport(d, x) && isfinite(x) || return oftype(H, -Inf)
    _is_point_mass(d.dist, x) && return _point_logpdf(d, x)
    θ = d.effect.multipliers[i]
    # A zero multiplier switches the density off, whatever the base has there.
    # A dual number at zero can compare as greater than zero.
    primal(θ) > 0 || return oftype(H, -Inf)
    _spent(d.dist, x) && return convert(typeof(H), _logpdf_at_end(d, x))
    # With no survival left the hazard is infinite. `_base_hazard` handles that.
    isfinite(here) || return log(θ * _base_hazard(d.dist, x)) - H
    return log(θ) + logpdf(d.dist, x) - here - H
end

pdf(d::_PiecewiseModified, x::Real) = _by_segment(_plain_pdf, d, x)

# Not the exponential of the log density, which has no derivative where the
# multiplier is zero.
function _plain_pdf(d::_PiecewiseModified, x::Real)
    i, here, H = _segment_hazard(d, x)
    inside = insupport(d, x) && isfinite(x) && isfinite(here) &&
        !_is_point_mass(d.dist, x) && !_spent(d.dist, x)
    inside || return exp(_plain_logpdf(d, x))
    return d.effect.multipliers[i] * exp(logpdf(d.dist, x) - here - H)
end

@doc "

Compute the quantile by exact segment-wise inversion of the piecewise-constant
cumulative hazard (see `invlogccdf`).

A trailing zero multiplier (as [`gate`](@ref) builds) can leave the law
defective (sub-stochastic); when the requested `p` exceeds the total mass
the quantile is undefined and this throws a `DomainError`.

See also: [`cdf`](@ref)
"
function quantile(d::_PiecewiseModified, p::Real)
    return _replayed(_plain_quantile, d, p)
end

function _plain_quantile(d::_PiecewiseModified, p::Real)
    _check_quantile_arg(p)
    p == zero(p) && return float(minimum(d))
    lp = p == one(p) ? oftype(float(p), -Inf) : log1p(-p)
    return _plain_invlogccdf(d, lp)
end

# Exact inversion of the piecewise cumulative hazard: find the segment that
# holds `-lp`, then invert the log survival of the base in closed form.
function invlogccdf(d::_PiecewiseModified, lp::Real)
    return _replayed(_plain_invlogccdf, d, lp)
end

function _plain_invlogccdf(d::_PiecewiseModified, lp::Real)
    _check_invlogccdf_arg(lp)
    (; breaks, multipliers) = d.effect
    (; cumhaz, logS) = d.starts
    lo = float(minimum(d.dist))
    lp == 0 && return lo
    # The last segment that starts below the target. A segment with no hazard
    # starts where the one after it does, so it is never the last one.
    i = searchsortedfirst(cumhaz, -lp; lt = <) - 1
    primal(multipliers[i]) > 0 || throw(
        _defective_law_error(
            d, lp,
            "its log-survival plateaus above $(lp), so invlogccdf is undefined",
        )
    )
    x = _invlogccdf(d.dist, logS[i] + (lp + cumhaz[i]) / multipliers[i])
    lower = i == 1 ? lo : max(lo, float(breaks[i - 1]))
    upper = i > length(breaks) ? float(Inf) : float(breaks[i])
    return clamp(float(x), lower, upper)
end

# A gated (defective) piecewise law returns `missing` for non-occurrence, like
# the other defective-capable paths; a proper schedule always returns a number.
function Base.rand(rng::AbstractRNG, d::_PiecewiseModified)
    return _rand_occurrence(rng, d, occurrence_probability(d))
end
function Base.rand(rng::AbstractRNG, d::_PiecewiseModified, n::Int)
    return _rand_batch(rng, d, n)
end

# ============================================================================
# Shared continuous interface: derive the rest from logccdf / logpdf
# ============================================================================

const _ContinuousModified = Modified{
    <:Any, <:Union{Real, _Callable, PiecewiseEffect}, <:HazardLink, Continuous,
}

@doc "

Compute the probability density function.

See also: [`logpdf`](@ref)
"
pdf(d::_ContinuousModified, x::Real) = exp(logpdf(d, x))

@doc "

Compute the complementary cumulative distribution function.

See also: [`logccdf`](@ref)
"
ccdf(d::_ContinuousModified, x::Real) = exp(logccdf(d, x))

@doc "

Compute the cumulative distribution function.

See also: [`ccdf`](@ref), [`logcdf`](@ref)
"
cdf(d::_ContinuousModified, x::Real) = -expm1(logccdf(d, x))

@doc "

Compute the log cumulative distribution function.

See also: [`cdf`](@ref)
"
logcdf(d::_ContinuousModified, x::Real) = log1mexp(logccdf(d, x))

# The log survival has no derivative past the end of a law that is certain to
# occur, though the survival does, so these start from the survival there.
ccdf(d::_IdentityModified, x::Real) =
    _replayed(_from_survival, d, x, identity, exp)
cdf(d::_IdentityModified, x::Real) =
    _replayed(_from_survival, d, x, S -> 1 - S, l -> -expm1(l))
logcdf(d::_IdentityModified, x::Real) =
    _replayed(_from_survival, d, x, S -> log1p(-S), log1mexp)

# `f` of the survival where it is a product, and `g` of its log elsewhere.
function _from_survival(d::_IdentityModified, x::Real, f::F, g::G) where {F, G}
    β = d.effect
    top = maximum(d.dist)
    past = _may_not_occur(typeof(d.dist)) && x >= top && isfinite(top) &&
        β >= zero(β)
    past || return g(_plain_logccdf(d, x))
    return f(ccdf(d.dist, x) * exp(-β * (top - minimum(d.dist))))
end

function quantile(d::_NumericModified, p::Real)
    return _replayed(_plain_quantile, d, p)
end

function _plain_quantile(d::_NumericModified, p::Real)
    _check_quantile_arg(p)
    p == zero(p) && return float(minimum(d))
    p == one(p) && return _plain_invlogccdf(d, oftype(float(p), -Inf))
    return _cdf_quantile(d, p)
end

@doc "

Compute the inverse log complementary cumulative distribution function on the
numeric cumulative-hazard path by bracketing `logccdf`.

See also: [`logccdf`](@ref), [`quantile`](@ref)
"
function invlogccdf(d::_NumericModified, lp::Real)
    return _replayed(_plain_invlogccdf, d, lp)
end

function _plain_invlogccdf(d::_NumericModified, lp::Real)
    _check_invlogccdf_arg(lp)
    lp == zero(lp) && return float(minimum(d))
    if isinf(lp)
        is_defective(d) && throw(
            _defective_law_error(
                d, lp,
                "its total probability mass is below 1, so -Inf log-survival " *
                    "cannot be reached",
            )
        )
        return float(maximum(d))
    end
    return _logccdf_quantile(d, lp)
end

# Sampling a defective law: with probability `1 - occurrence_probability(d)` the
# event never occurs, which is reported as `missing` (aligned with
# ComposedDistributions) rather than an error. A proper law always returns a
# number.
const _DefectiveCapable = Union{_IdentityModified, _NumericModified}

function Base.rand(rng::AbstractRNG, d::_DefectiveCapable)
    return _rand_occurrence(rng, d, occurrence_probability(d))
end

# Hazard inversion: draw a log-survival level `-Exp(1)` and invert it; a level
# below the residual survival `1 - p_occ` is never reached, so the event does
# not occur.
function _rand_occurrence(rng::AbstractRNG, d, p_occ)
    lp = -randexp(rng)
    return lp > log1p(-p_occ) ? invlogccdf(d, lp) : missing
end

# An added hazard is an exponential risk that competes with the event, so the
# draw is the earlier of the two. A base that never happens leaves the other.
function _rand_occurrence(rng::AbstractRNG, d::_IdentityModified, p_occ)
    d.effect > 0 || return invoke(
        _rand_occurrence, Tuple{AbstractRNG, Any, Any}, rng, d, p_occ
    )
    added = minimum(d.dist) + randexp(rng) / d.effect
    drawn = rand(rng, d.dist)
    ismissing(drawn) || return min(drawn, added)
    # The added hazard stops at the end of the support.
    return added <= maximum(d.dist) ? added : missing
end

# `Distributions` allocates `Vector{eltype}` for a batch, which cannot hold
# `missing`; collect explicitly and narrow back to `Float64` when every draw
# occurred.
function Base.rand(rng::AbstractRNG, d::_DefectiveCapable, n::Int)
    return _rand_batch(rng, d, n)
end

function _rand_batch(rng::AbstractRNG, d, n::Int)
    p_occ = occurrence_probability(d)
    xs = [_rand_occurrence(rng, d, p_occ) for _ in 1:n]
    return any(ismissing, xs) ? xs : identity.(xs)
end

# A wrapper keeps the occurrence probability of the law it wraps: an affine
# map, a likelihood weight or a forward transform changes where the event falls
# or how it is scored, not whether it happens.
const _OccurrenceWrapper = Union{Affine, Weighted, Transformed}

function occurrence_probability(d::_OccurrenceWrapper)
    return occurrence_probability(get_dist(d))
end
# A thinned law holds the thinning probability on top of the inner mass.
function occurrence_probability(d::Transformed{<:Any, <:ThinOp})
    return d.op.factor * occurrence_probability(get_dist(d))
end

# Whether a draw from a wrapped law can be `missing` (the event never occurs),
# decided from the type so a batch draw is concretely typed.
_may_not_occur(::Type) = false
_may_not_occur(::Type{<:_DefectiveCapable}) = true
_may_not_occur(::Type{<:_PiecewiseModified}) = true
_may_not_occur(::Type{<:_LogModified{D}}) where {D} = _may_not_occur(D)
_may_not_occur(::Type{<:Affine{D}}) where {D} = _may_not_occur(D)
_may_not_occur(::Type{<:Weighted{D}}) where {D} = _may_not_occur(D)
_may_not_occur(::Type{<:Transformed{D}}) where {D} = _may_not_occur(D)
_may_not_occur(::Type{<:Transformed{<:Any, <:ThinOp}}) = true

# `Distributions` allocates `Vector{eltype}` for a batch, which cannot hold
# `missing`. A wrapper over a defective-capable law collects the draws itself;
# every other wrapper keeps the standard batch path.
function Base.rand(rng::AbstractRNG, d::_OccurrenceWrapper, n::Int)
    _may_not_occur(typeof(d)) || return invoke(
        rand,
        Tuple{
            AbstractRNG,
            Distributions.Sampleable{Distributions.Univariate},
            Int,
        },
        rng, d, n
    )
    xs = [rand(rng, d) for _ in 1:n]
    return any(ismissing, xs) ? xs : identity.(xs)
end

# ============================================================================
# Discrete base: exact per-bin reporting-hazard reconstruction
# ============================================================================
#
# The discrete path lifts the per-bin reporting hazard onto a distribution: the
# base PMF over the integer grid is reshaped per bin through the link
# (`h*_d = g⁻¹(g(h_d) + effect_d)`), then the interval masses come straight from
# the reconstructed PMF. The `effect` is a per-bin vector, which selects this
# path and keeps it disjoint from the continuous method sets. Works for any
# link, including a user callable, since each bin is the cheap scalar map. See
# `reporting_hazard.jl` for the vector helpers.
#
# Scope note: the grid is the law's own support points, one per effect entry,
# so a non-unit or irregular lattice works as well as the integers. The points
# come from the law's `Distributions.support` when that is a finite vector or
# range, else from the support minimum at the law's lattice step (1 for an
# integer-valued law, or the interval width of an interval-censored law).
# CensoredDistributions' epinowcast reference-by-report expected-count MATRIX
# layer stays upstream.

const _DiscreteModified = Modified{
    <:Any, <:AbstractVector, <:HazardLink, Discrete,
}

# The first `n` support points of a discrete law. A law that lists its support
# (a finite vector or range, e.g. `DiscreteNonParametric`, which may be
# irregular) is used as given; otherwise the points step from the support
# minimum by the law's lattice step.
function _support_points(dist, n::Int)
    s = _listed_support(dist)
    if s !== nothing && length(s) >= n
        return [float(s[i]) for i in 1:n]
    end
    m = minimum(dist)
    step = _lattice_step(dist)
    return [float(m + (i - 1) * step) for i in 1:n]
end

# Whether a law puts its mass on a lattice of points. An interval-censored law
# does, although its value support is the generic one, so its package extension
# says so.
_is_lattice(dist) = _value_support(typeof(dist)) === Discrete
_is_lattice(d::_OccurrenceWrapper) = _is_lattice(get_dist(d))

# `Distributions.support` for a finite listing, `nothing` otherwise (an
# unbounded law has no finite listing and a duck-typed one may not define it).
function _listed_support(dist)
    isfinite(minimum(dist)) && isfinite(maximum(dist)) || return nothing
    applicable(Distributions.support, dist) || return nothing
    s = Distributions.support(dist)
    return (s isa AbstractVector || s isa AbstractRange) &&
        all(isfinite, (first(s), last(s))) ? s : nothing
end

_listed_support(d::Union{Weighted, Transformed}) = _listed_support(get_dist(d))
function _listed_support(d::Affine)
    points = _listed_support(get_dist(d))
    return points === nothing ? nothing : d.scale .* points .+ d.shift
end

# The spacing of a regular lattice: 1 for the integers. A law with a wider
# regular lattice (CensoredDistributions' interval censoring) extends this in
# its package extension.
_lattice_step(dist) = 1
_lattice_step(d::Union{Weighted, Transformed}) = _lattice_step(get_dist(d))
_lattice_step(d::Affine) = d.scale * _lattice_step(get_dist(d))

# The law's support point nearest to `x`: a member of its listed support, or a
# whole number of lattice steps from its minimum.
function _nearest_point(dist, x::Real)
    s = _listed_support(dist)
    s === nothing || return float(argmin(point -> abs(point - x), s))
    m, step = minimum(dist), _lattice_step(dist)
    origin = isfinite(m) ? m : zero(m)
    return float(max(origin + round((x - origin) / step) * step, m))
end

# `x`, or the support point that is within `slack` of it. A value just further
# off is moved to `16 * slack` from the point, on its own side: the law inside
# may allow for rounding too and read it as the point. Nothing changes between
# two support points.
function _snap(dist, x::Real, slack)
    x_p = primal(x)
    isfinite(x_p) || return x
    point = primal(_nearest_point(dist, x_p))
    gap = x_p - point
    abs(gap) <= slack && return oftype(x, point)
    abs(gap) < 16 * slack || return x
    return oftype(x, point + copysign(16 * slack, gap))
end

function _on_support_points(dist, x::Real)
    return isfinite(x) && x == _nearest_point(dist, x)
end

# The grid: one support point per effect entry.
_discrete_grid(d::_DiscreteModified) =
    _support_points(d.dist, length(d.effect))

# The last effect is on the last point that has any mass.
maximum(d::_DiscreteModified) = last(_discrete_grid(d))
function insupport(d::_DiscreteModified, x::Real)
    return isfinite(x) && _discrete_point(d, _discrete_grid(d), x) != 0
end

# The PMF over the grid, once the link has changed the hazard. It needs every
# bin, so the functions below build it once for all their points.
function _modified_pmf(d::_DiscreteModified, grid)
    return _apply_hazard_link(_base_pmf(d, grid), d.effect, d.link)
end
_base_pmf(d::_DiscreteModified, grid) = map(g -> pdf(d.dist, g), grid)

# Index of the grid bin containing `x` (1-based), or 0 if outside the grid. A
# bin runs from its support point to the next one; the last runs one lattice
# width past its point.
function _discrete_bin(d::_DiscreteModified, grid, x::Real)
    n = length(grid)
    # A point that rounding put just below a grid point is in its bin.
    b = searchsortedlast(grid, x + 4 * eps(float(primal(x))))
    b == 0 && return 0
    width = n >= 2 ? grid[n] - grid[n - 1] : float(_lattice_step(d.dist))
    return (b == n && x >= grid[n] + width) ? 0 : b
end

# The index of the support point `x`, or 0 if it is not one.
function _discrete_point(d::_DiscreteModified, grid, x::Real)
    b = _discrete_bin(d, grid, x)
    b == 0 && return 0
    slack = 8 * eps(float(primal(x)))
    return abs(primal(x) - primal(grid[b])) <= slack ? b : 0
end

# The mass in a bin and its log, where bin 0 has none.
_mass(p, b) = b == 0 ? zero(eltype(p)) : p[b]
_log_mass(p, b) = b == 0 ? convert(eltype(p), -Inf) : log(p[b])

# `f` for every bin, in a loop because Enzyme rejects a closure over the PMF.
function _at_bins(f, p, bins)
    out = similar(p, length(bins))
    for (i, b) in enumerate(bins)
        out[i] = f(p, b)
    end
    return out
end

@doc "

Compute the probability mass at `x` on the discrete per-bin reporting-hazard
path. A value between two support points has none.

See also: [`logpdf`](@ref), [`cdf`](@ref)
"
function pdf(d::_DiscreteModified, x::Real)
    grid = _discrete_grid(d)
    return _mass(_modified_pmf(d, grid), _discrete_point(d, grid, x))
end
function pdf(d::_DiscreteModified, xs::AbstractVector{<:Real})
    grid = _discrete_grid(d)
    bins = [_discrete_point(d, grid, x) for x in xs]
    return _at_bins(_mass, _modified_pmf(d, grid), bins)
end

@doc "

Compute the log probability mass on the discrete per-bin path.

It is `-Inf` for effects that give a hazard outside 0 to 1, so that a sampler
can move away from them.
The other functions of such a law throw a `DomainError`.

See also: [`pdf`](@ref)
"
function logpdf(d::_DiscreteModified, x::Real)
    grid = _discrete_grid(d)
    hazard = _linked_hazard(_base_pmf(d, grid), d.effect, d.link)
    # An impossible hazard leaves no point with any mass.
    possible = _impossible_bin(hazard) === nothing
    bin = possible ? _discrete_point(d, grid, x) : 0
    return _log_mass(hazard_to_pmf(hazard), bin)
end
function logpdf(d::_DiscreteModified, xs::AbstractVector{<:Real})
    grid = _discrete_grid(d)
    hazard = _linked_hazard(_base_pmf(d, grid), d.effect, d.link)
    possible = _impossible_bin(hazard) === nothing
    bins = [possible ? _discrete_point(d, grid, x) : 0 for x in xs]
    return _at_bins(_log_mass, hazard_to_pmf(hazard), bins)
end
function loglikelihood(d::_DiscreteModified, xs::AbstractVector{<:Real})
    return sum(logpdf(d, xs))
end

@doc "

Compute the cumulative distribution function on the discrete per-bin path.

See also: [`logcdf`](@ref)
"
function cdf(d::_DiscreteModified, x::Real)
    grid = _discrete_grid(d)
    p = _modified_pmf(d, grid)
    return _cumulated(cumsum(p), d, grid, x)
end
function cdf(d::_DiscreteModified, xs::AbstractVector{<:Real})
    grid = _discrete_grid(d)
    totals = cumsum(_modified_pmf(d, grid))
    out = similar(totals, length(xs))
    for (i, x) in enumerate(xs)
        out[i] = _cumulated(totals, d, grid, x)
    end
    return out
end
function _cumulated(totals, d, grid, x)
    b = _discrete_bin(d, grid, x)
    b == 0 || return totals[b]
    return x < first(grid) ? zero(eltype(totals)) : one(eltype(totals))
end

@doc "

Compute the complementary cumulative distribution on the discrete per-bin path.

See also: [`cdf`](@ref)
"
ccdf(d::_DiscreteModified, x::Real) = 1 - cdf(d, x)
ccdf(d::_DiscreteModified, xs::AbstractVector{<:Real}) = 1 .- cdf(d, xs)

@doc "

Compute the log cumulative distribution on the discrete per-bin path.

See also: [`cdf`](@ref)
"
logcdf(d::_DiscreteModified, x::Real) = log(cdf(d, x))
logcdf(d::_DiscreteModified, xs::AbstractVector{<:Real}) = log.(cdf(d, xs))

@doc "

Compute the log complementary cumulative distribution on the discrete per-bin
path.

See also: [`ccdf`](@ref)
"
logccdf(d::_DiscreteModified, x::Real) = log(ccdf(d, x))
logccdf(d::_DiscreteModified, xs::AbstractVector{<:Real}) = log.(ccdf(d, xs))

@doc "

Compute the quantile on the discrete per-bin reporting-hazard path: the first
support point the cdf reaches `q` at.

See also: [`cdf`](@ref)
"
function quantile(d::_DiscreteModified, q::Real)
    _check_quantile_arg(q)
    grid = _discrete_grid(d)
    p = _modified_pmf(d, grid)
    acc = zero(eltype(p))
    for b in eachindex(p)
        acc += p[b]
        acc >= q && return grid[b]
    end
    return last(grid)
end

@doc "

Compute the inverse log complementary cumulative distribution function on the
discrete per-bin reporting-hazard path.

See also: [`logccdf`](@ref)
"
function invlogccdf(d::_DiscreteModified, lp::Real)
    _check_invlogccdf_arg(lp)
    grid = _discrete_grid(d)
    p = _modified_pmf(d, grid)
    n = length(p)
    lp == zero(lp) && return first(grid)
    isinf(lp) && return grid[n]
    rem = sum(p)
    for b in 1:(n - 1)
        rem -= p[b]
        (rem <= zero(rem) || log(rem) <= lp) && return grid[b]
    end
    return grid[n]
end

@doc "

Generate a random sample by inversion of the reconstructed PMF.

See also: [`pdf`](@ref), `invlogccdf`
"
Base.rand(rng::AbstractRNG, d::_DiscreteModified) = only(rand(rng, d, 1))

# The draws are support points, which are floats on a non-integer lattice, so a
# batch must not allocate the integer `eltype` a discrete law defaults to.
function Base.rand(rng::AbstractRNG, d::_DiscreteModified, n::Int)
    grid = _discrete_grid(d)
    totals = cumsum(_modified_pmf(d, grid))
    return [
        grid[min(searchsortedfirst(totals, rand(rng)), length(grid))]
            for _ in 1:n
    ]
end

# ============================================================================
# Batched observations
# ============================================================================
#
# A vector observation on a modifier is per-point (the result is a vector),
# unlike the Product{Weighted} joint-scalar convention. A closed form maps the
# scalar methods. The discrete path has its own methods, which build the PMF
# once, and a law whose hazard is integrated or scanned does that once.
_has_batched_method(f, ::_DiscreteModified) = true
_has_batched_method(f, d::Modified) = _shares_work(d)
_shares_work(d) = false
_shares_work(::_NumericModified) = true
_shares_work(::_LogModified) = false
# With nothing cut off there is only the one step on a tape to share.
function _shares_work(d::_IdentityModified)
    return d.effect < zero(d.effect) || !_off_tape(typeof(d))
end

for f in (:pdf, :logpdf, :cdf, :logcdf, :ccdf, :logccdf)
    @eval function Distributions.$f(d::Modified, x::AbstractVector{<:Real})
        length(x) > 1 && _shares_work(d) &&
            return _in_one_pass(Distributions.$f, d, x)
        return _each_point(Distributions.$f, d, x)
    end
end

function loglikelihood(
        d::Union{_NumericModified, _IdentityModified},
        xs::AbstractVector{<:Real}
    )
    return sum(logpdf(d, xs))
end

# A loop, because Enzyme rejects a closure over an active law beside constant
# points.
function _each_point(f::F, d, xs, shared = nothing) where {F}
    T = float(promote_type(eltype(xs), safe_partype(d)))
    out = Vector{T}(undef, length(xs))
    for (i, x) in enumerate(xs)
        out[i] = isnothing(shared) ? f(d, x) : f(d, x, _share(shared, i))
    end
    return out
end

_in_one_pass(::typeof(logpdf), d, xs) = _replayed(_plain_logpdfs, d, xs)
_in_one_pass(::typeof(logccdf), d, xs) = _replayed(_plain_logccdfs, d, xs)
_in_one_pass(::typeof(pdf), d, xs) = exp.(logpdf(d, xs))
_in_one_pass(::typeof(ccdf), d, xs) = exp.(logccdf(d, xs))
_in_one_pass(::typeof(cdf), d, xs) = -expm1.(logccdf(d, xs))
_in_one_pass(::typeof(logcdf), d, xs) = log1mexp.(logccdf(d, xs))

_plain_logpdfs(d, xs) = _each_point(_plain_logpdf, d, xs, _shared_work(d, xs))
_plain_logccdfs(d, xs) = _each_point(_plain_logccdf, d, xs, _shared_work(d, xs))

# The clamp knots up to the furthest point serve every point.
struct _SharedKnots{T}
    knots::Vector{T}
end
_share(shared::_SharedKnots, i) = shared.knots
_share(cumhaz::AbstractVector, i) = cumhaz[i]

_shared_work(d::_IdentityModified, xs) = _SharedKnots(_batch_knots(d, xs))
_shared_work(d::_NumericModified, xs) = _cumhazards(d, xs)

# The clamp knots up to the furthest point, on primal values. One function, so
# that Enzyme sees a constant vector whether or not there are any.
function _batch_knots(d::_IdentityModified, xs)
    m = primal(float(minimum(d.dist)))
    d.effect < zero(d.effect) || return typeof(m)[]
    top = m
    for x in xs
        primal(x) < Inf && (top = max(top, primal(x)))
    end
    return _identity_knots(d, top)
end

# ============================================================================
# Sub-stochastic laws: occurrence_probability and is_defective
# ============================================================================
#
# A negative additive-hazard effect (the identity-link clamped closed form)
# or a clamped numeric cumulative-hazard modification can leave part of the
# base's probability mass escaping past the support: the modified law is
# sub-stochastic, its `cdf` converging to a value below one.
# `occurrence_probability` exposes that limiting value as a queryable quantity
# and `is_defective`
# reports whether any mass is missing, so a caller can inspect the deficit
# before issuing a `quantile` query that would otherwise throw (see
# their defective-law `DomainError`s above). The complementary `ccdf`
# already reports the residual deficit consistently (`ccdf(d, x) -> 1 -
# occurrence_probability(d)` as `x` grows through the support), since it is the
# same clamped survival the closed forms and the quadrature extension compute;
# no separate bookkeeping is needed.
#
# Scope: a `Modified` law can hold less than unit mass. `affine`, `weight` and
# `thin` forward the mass of the law they wrap (a `thin` also multiplies by its
# factor), so a stack over a `Modified` law reports the same deficit.

const _DEFECTIVE_TOL = 1.0e-9

@doc "

Return the total probability mass a [`Modified`](@ref) law holds.

`1` for a proper law; below `1` for a sub-stochastic (defective) law, where a
negative additive-hazard effect (or a clamped numeric hazard modification) has
left part of the base's mass escaping past the support. The complementary
`ccdf` reports the residual deficit consistently: `ccdf(d, x)` converges to
`1 - occurrence_probability(d)` as `x` grows through the support.
Sampling a defective law with `rand(rng, d)` returns `missing` with that
probability, and a batch `rand(rng, d, n)` is then a
`Vector{Union{Missing, Float64}}`.

# Arguments
- `d`: a [`Modified`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# Late events lose all their hazard, so some never happen.
d = modify(LogNormal(1.5, 0.5), -0.2; link = identity)
round(occurrence_probability(d); digits = 4)

# output

0.9893
```

# See also
- [`is_defective`](@ref): whether any mass is missing.
"
occurrence_probability(::Modified)

@doc "

Report whether a law is sub-stochastic (defective).

`true` when [`occurrence_probability`](@ref)`(d) < 1`.

# Arguments
- `d`: a [`Modified`](@ref) distribution, or any wrapper around one
  (`affine`, `weight`, `thin`) or a distribution that defines
  [`occurrence_probability`](@ref).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# An Exponential keeps a constant hazard, so every event still happens.
d = modify(Exponential(1.0), -0.5; link = identity)
is_defective(d)

# output

false
```

# See also
- [`occurrence_probability`](@ref): the mass the law actually holds.
"
is_defective(d) = occurrence_probability(d) < 1 - _DEFECTIVE_TOL

# Proportional hazards (log link): S* = S^θ, θ = exp(β) > 0, so the share of
# events that never happen is that of the base to the power θ.
function occurrence_probability(d::_LogModified)
    _may_not_occur(typeof(d)) || return 1.0
    return -expm1(exp(d.effect) * log1p(-occurrence_probability(d.dist)))
end

# Additive hazards (identity link): a positive effect keeps the hazard above
# zero for ever, so every event happens on an unbounded support. Otherwise the
# base or the clamped hazard can leave mass out.
function occurrence_probability(d::_IdentityModified)
    return _replayed(_plain_occurrence_probability, d)
end

function _plain_occurrence_probability(d::_IdentityModified)
    β = d.effect
    proper = β >= zero(β) && !_may_not_occur(typeof(d.dist))
    return proper ? 1.0 : _defective_occurrence_probability(d)
end

# Discrete per-bin reporting hazard: the final-bin hazard is pinned to one,
# so the reconstructed PMF always sums to one. Never defective.
occurrence_probability(::_DiscreteModified) = 1.0

# Numeric cumulative-hazard path (callable/general-link effect): a clamped
# hazard can likewise leave escaping mass, so it is searched the same way.
function occurrence_probability(d::_NumericModified)
    return _replayed(_plain_occurrence_probability, d)
end

function _plain_occurrence_probability(d::_NumericModified)
    return _defective_occurrence_probability(d)
end

# Piecewise-constant multiplier: only a trailing zero multiplier (as `gate`
# builds) leaves the law over a proper base defective, and the mass is then
# exactly the cdf at the last breakpoint.
function occurrence_probability(d::_PiecewiseModified)
    return _by_segment(_plain_occurrence_probability, d)
end

function _plain_occurrence_probability(d::_PiecewiseModified)
    (; breaks, multipliers) = d.effect
    if primal(last(multipliers)) > 0
        _may_not_occur(typeof(d.dist)) || return one(float(minimum(d)))
        return _defective_occurrence_probability(d)
    end
    cap = isempty(breaks) ? float(minimum(d)) : float(last(breaks))
    return cdf(d, cap)
end

# The share of events that never happen: a hazard cannot be summed to infinity.
_logccdf_at_infinity(d) = log(max(1 - occurrence_probability(d), 0))

# The limiting cdf as x grows without bound: the total probability mass a
# clamped modified law holds. It is exact at a finite upper support bound.
# Otherwise the range doubles until the cdf stops rising, because a modified law
# can be far wider than its base: removing most of an Exponential's hazard
# leaves a proper law with a much longer tail.
function _defective_occurrence_probability(d)
    hicap = float(maximum(d.dist))
    isfinite(hicap) && return cdf(d, hicap)
    # The range is a search window, so it is found on primal values.
    dist_p = primal_distribution(d.dist)
    lo = float(minimum(dist_p))
    isfinite(lo) || (lo = _low_end(dist_p))
    width = max(float(_event_quantile(dist_p, 1 - 1.0e-12)) - lo, one(lo))
    mass = cdf(d, lo + width)
    while isfinite(2 * width)
        width *= 2
        previous, mass = mass, cdf(d, lo + width)
        mass - previous <= _DEFECTIVE_TOL && break
    end
    return mass
end

# `Modified` wraps its base, so a `thin` beneath it is peeled too (see
# `thin_factors` in Transformed.jl).
thin_factors(d::Modified) = thin_factors(get_dist(d))
