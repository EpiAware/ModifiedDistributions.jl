# Public API — ModifiedDistributions.jl

    ModifiedDistributions

Unary modifiers that wrap one univariate distribution (either a
`Distributions.UnivariateDistribution` or any object implementing the
univariate interface): an affine transform ([`affine`](@ref)), a likelihood
weight ([`weight`](@ref)), a hazard modification ([`modify`](@ref)), an
exponential tilt ([`tilt`](@ref)), a condition on an event
([`conditioned_on`](@ref)), and forward-series transforms ([`thin`](@ref) /
[`cumulative`](@ref)).
Adds methods for the generic [`get_dist`](@ref) unwrap
protocol owned by ConvolvedDistributions.

When ComposedDistributions.jl is loaded, a package extension additionally lets
the modifier verbs apply across a composed `Sequential` chain by modifying the
univariate scalar the chain observes (its convolved total).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = LogNormal(1.5, 0.5)
ad = affine(d; scale = 2.0, shift = 1.0)
get_dist(ad) === d

# output

true
```

## `AbstractModifiedDistribution`


Supertype of the wrappers that modify one inner distribution:
[`Affine`](@ref), [`Weighted`](@ref), [`Transformed`](@ref),
[`Modified`](@ref), [`Tilted`](@ref), [`TimeThinned`](@ref) and
[`ConditionedOn`](@ref).
It is parametric on variate form.

Required methods a concrete subtype implements (the leaf interface):

- an inner distribution, returned by [`get_dist`](@ref);
- the univariate interface (`pdf` / `logpdf` / `cdf` / `quantile` /
  `minimum` / `maximum` / `insupport` / `params`), forwarded or specialised;
- optionally `Base.show`; the default prints `Name(inner)`.

ComposedDistributions.jl peels a modifier leaf through `get_dist`.
Its `rewrap_leaf` verb and table hooks (`node_attributes` / `from_table`) are
not part of this package's contract.
Their methods for modifier leaves live in this package's own
`ModifiedDistributionsComposedDistributionsExt`, which loads automatically when
ComposedDistributions.jl is present.

Verify a subtype with
`ModifiedDistributions.TestUtils.test_modified_interface`.

## `Affine`


The distribution of a deterministic affine transform `Y = scale * X + shift`
of an inner distribution `X`, with `scale > 0` and any real `shift`.

For a continuous inner distribution, computed by the change-of-variables for a
strictly increasing affine map: with `x = (y - shift) / scale`,

```math
f_Y(y) = f_X\!\left(\frac{y - \text{shift}}{\text{scale}}\right)
         \frac{1}{\text{scale}}, \qquad
F_Y(y) = F_X\!\left(\frac{y - \text{shift}}{\text{scale}}\right).
```

For an inner distribution on a lattice (a discrete or interval-censored one),
the probability mass moves to the rescaled lattice without the Jacobian term: `P(Y = y) = P(X = (y - shift) / scale)`.

`Affine` is a `UnivariateDistribution` with the value support of the inner
distribution, so it works anywhere a distribution is expected.

# See also
- [`affine`](@ref): constructor function

## `ConditionedOn`



A distribution conditioned on an event: the law of ``X`` given that
`pred(X)` is true.

Construct it with [`conditioned_on`](@ref)`(dist, pred; prob, max_tries)`.
It wraps any distribution, a composed law included: `pred` receives exactly what
`rand` returns for the base, whether a number or a record of draws.

- `rand` draws from the base until `pred` holds, and throws an error after
  `max_tries` draws that all fail.
- `logpdf` is `logpdf(dist, x) - log(prob)` where `pred(x)` holds and `-Inf`
  elsewhere. It needs `prob`, the probability of the condition under the
  base: a number, or a function of the base law, so that it moves with fitted
  parameters. Without `prob`, `logpdf` throws an error.
- `cdf` and `quantile` are not available: they need the probability of the
  condition up to each point, which a general `pred` does not give.

# Fields
- `dist`: the base distribution.
- `pred`: the event, a function from a value to `true` or `false`.
- `prob`: `nothing`, the probability of the event, or a function of the base
  law that returns it.
- `max_tries`: the most draws `rand` tries before it gives up.

See also: [`conditioned_on`](@ref)

## `HazardLink`


A link for the hazard modification carried by a [`Modified`](@ref)
distribution.

The modification acts on the hazard through the link `g`,

```math
h^{*}(t) = g^{-1}\!\big(g(h(t)) + \text{effect}\big),
```

so `log` gives proportional hazards and `identity` gives additive hazards. A
`HazardLink` pairs the link `g` with its inverse `invlink` (`g⁻¹`); the three
named links ([`LogLink`](@ref), [`IdentityLink`](@ref), [`LogitLink`](@ref))
are built-in, and any invertible callable can be wrapped with
[`hazard_link`](@ref). The log and identity links have analytic forms; a
general link is integrated numerically.

# See also
- [`modify`](@ref): the verb that builds a [`Modified`](@ref) distribution.

## `IdentityLink`

    IdentityLink

The identity link (additive hazards): `g = g⁻¹ = identity`.

`IdentityLink` adds to the cumulative hazard from the support minimum `m`,
``S^{*}(t) = S(t)\,e^{-\beta (t - m)}``, the additive-hazards form. A
non-negative effect uses that closed form over the support of the base, and
adds nothing past its end; a negative effect can push the
hazard below zero, so the model is the clamped hazard
``h^{*}(t) = \max(h(t) + \beta, 0)`` and the survival is reconstructed
exactly from the base's cumulative hazard between the clamp knots (no
quadrature). A finite lower support bound `m` is required either way (see
[`modify`](@ref)).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# Additive-hazards modification of an Exponential delay.
modify(Exponential(1.0), 0.5; link = ModifiedDistributions.IdentityLink)

# output

modify(Exponential(1.0), 0.5; link = identity)
```

# See also
- [`modify`](@ref): the verb that consumes a link.
- [`HazardLink`](@ref): the underlying link type.

## `LogLink`

    LogLink

The log link (proportional hazards): `g = log`, `g⁻¹ = exp`.

`LogLink` scales the survival function, ``S^{*} = S^{e^{\beta}}``, the
proportional-hazards form, and is the default link of [`modify`](@ref).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# Proportional-hazards modification of an Exponential delay.
modify(Exponential(1.0), 0.5; link = ModifiedDistributions.LogLink)

# output

modify(Exponential(1.0), 0.5)
```

# See also
- [`modify`](@ref): the verb that consumes a link.
- [`HazardLink`](@ref): the underlying link type.

## `LogitLink`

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

modify(DiscreteNonParametric([0, 1, 2, 3, 4], [0.2, 0.2, 0.2, 0.2, 0.2]), [0.3, 0.3, 0.3, 0.3, 0.3]; link = logit)
```

# See also
- [`modify`](@ref): the verb that consumes a link.
- [`HazardLink`](@ref): the underlying link type.

## `Modified`


A distribution whose hazard is modified through a link.

`Modified` carries a base distribution `dist`, a hazard `effect` and a
[`HazardLink`](@ref) `link`, and lazily instantiates the modified hazard

```math
h^{*}(t) = g^{-1}\!\big(g(h(t)) + \text{effect}(t)\big)
```

in `logpdf`/`cdf`/`ccdf`/`rand`, where `g` is the link and
`h(t) = f(t)/S(t)` the base hazard. The modification is never materialised
eagerly, so a `Modified` composes with everything that consumes a
`UnivariateDistribution`.

The `effect` is a scalar, a callable `effect(t)`, or a per-bin
`AbstractVector`, and the evaluation path is chosen by dispatch on the base and
the link:

- continuous base, [`LogLink`](@ref) with a scalar effect: analytic
  proportional hazards, ``S^{*} = S^{e^{\beta}}``;
- continuous base, [`IdentityLink`](@ref) with a scalar effect and a finite
  lower support bound `m`: analytic additive hazards. A non-negative effect
  uses ``S^{*}(t) = S(t)\,e^{-\beta (t - m)}`` up to the end of the support,
  where the added hazard stops; a negative effect uses the
  clamped hazard ``h^{*}(t) = \max(h(t) + \beta, 0)``, whose cumulative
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
  ``H^{*}(t) = \int_m^t \max(g^{-1}(g(h(u)) + \text{effect}(u)), 0)\,du``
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

## `PiecewiseEffect`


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

piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5])
```

# See also
- [`modify`](@ref): the verb `piecewise_effect` is an `effect` argument to.
- [`gate`](@ref): the finite-window special case (a defective law).

## `PiecewiseProbability`



A detection probability that is constant on each segment between breakpoints.

The segments are `[-Inf, breaks[1])`, `[breaks[1], breaks[2])`, ...,
`[breaks[end], Inf)`, as for a [`piecewise_effect`](@ref), and segment `i` has
probability `probabilities[i]`.
Calling it at `t` gives the probability of the segment `t` falls in.

Build a thinned law from it with [`thin`](@ref)`(dist, breaks, probabilities)`.

# Fields
- `breaks`: strictly increasing breakpoints on the base's time axis.
- `probabilities`: one more entry than `breaks`, each in ``[0, 1]``.

## `Tilted`



An exponentially tilted continuous distribution, with density
`pdf(dist, t) * exp(rate * t) / M`, where `M = E[exp(rate * T)]` is the moment
generating function of `dist` at `rate`.

Construct it with [`tilt`](@ref), which returns the closed-form law for a
`Gamma`, `Exponential` or `Normal` base and a `Tilted` for any other
continuous base.
The normalising constant uses the base's `mgf` where `Distributions` defines
one, and a numeric integral otherwise.
The tilted law is proper, even when the base is defective.

The `cdf` is a numeric integral of the tilted density, and the
`quantile` inverts it.
The `ccdf` integrates the upper tail directly, so it keeps its relative
precision far into the tail.

# Fields
- `dist`: the base distribution.
- `rate`: the tilt `rate`.
- `logmgf`: `log(M)`, computed once at construction.

See also: [`tilt`](@ref)

## `TimeThinned`



A distribution thinned by a probability that depends on the event time: the
event at `t` is observed with probability `p(t)`, so the density is
`p(t) * pdf(dist, t)`.

Construct it with [`thin`](@ref)`(dist, p)` for a function `p`.
The law is defective, with the convention of a fixed [`thin`](@ref):

- [`occurrence_probability`](@ref) is the integral of `p(t) * pdf(dist, t)`;
- `cdf(d, Inf)` is that mass;
- `rand` returns `missing` when the event is not observed, so a batch draw is a
  `Vector{Union{Missing, Float64}}`;
- `quantile` and `invlogccdf` are undefined above the mass and throw a
  `DomainError`.

The mass and the `cdf` are numeric integrals.
`p` must return a value in ``[0, 1]``; a value outside it throws a
`DomainError` where it is evaluated.
A function carries no parameters, so only the base parameters join `params()`.

# Fields
- `dist`: the base distribution.
- `prob`: the detection probability as a function of the event time.
- `mass`: the occurrence probability, computed once at construction.

See also: [`thin`](@ref), [`occurrence_probability`](@ref)

## `Transformed`



A distribution carrying a forward-transform op, intended for a count series a
downstream convolution layer produces. A generic or [`cumulative`](@ref) op is
transparent to every distribution method (they delegate to the inner
distribution). A [`thin`](@ref) op makes the law defective: it holds the
thinning probability as its total mass. Construct with the generic
[`series_transform`](@ref) or the specialised [`thin`](@ref) /
[`cumulative`](@ref).

# See also
- [`series_transform`](@ref), [`thin`](@ref), [`cumulative`](@ref): constructors

## `Weighted`



A distribution wrapper that applies a weight to the log-probability of an
underlying distribution.
This is primarily used where observations have associated counts or weights.

Only the `logpdf` method is affected by the weight - all other methods (pdf,
cdf, sampling, etc.) delegate directly to the underlying distribution.

# Weight Types Supported

The `Weighted` struct supports three different weight scenarios:

1. **Real weights**: Constructor weight is a specific value (e.g., `2.5`)
2. **Missing weights**: Constructor weight is `missing`, allowing weights to be
   provided at observation time via joint observations `(value = x, weight = w)`
3. **Zero weights**: Handled specially to return `-Inf` and avoid NaN from
   `0 * -Inf`

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# Single weighted observation
d = LogNormal(1.5, 0.5)
wd = weight(d, 10.0)  # Observation with weight/count of 10

# Weighted log-probability calculation
observed_value = 2.0
weighted_logpdf = logpdf(wd, observed_value)

# Compare with manual calculation
manual_logpdf = 10.0 * logpdf(d, observed_value)
weighted_logpdf ≈ manual_logpdf

# output

true
```

## `affine`



Create an affine-transformed distribution `Y = scale * X + shift`.

For a distribution with a point mass, such as a `censored` one, use this and not
`scale * d + shift`, whose density is wrong at the point.

# Arguments
- `dist`: the inner distribution `X`.

# Keyword Arguments
- `scale`: positive multiplicative factor (default `1`).
- `shift`: additive offset (default `0`).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = affine(LogNormal(1.5, 0.5); scale = 2.0, shift = 1.0)
round(logpdf(d, 5.0); digits = 4)

# output

-2.9141
```

# See also
- [`Affine`](@ref): the wrapped type

## `apply_date_effects`



Modify a delay through its discrete-time hazard, with an effect on each date.

`apply_date_effects(pmf, effects)` is for an effect of the day on which an event
is reported, such as a weekend, whatever its delay.
An event of date `t` with delay `d` is reported on date `t + d`, so its hazard
gets `effects[t + d]` on the logit scale,

```math
\operatorname{logit}(h^{*}_{t,d}) = \operatorname{logit}(h_{t,d}) + \eta_{t+d}.
```

The result has a column for each date `t`, from 1, and a row for each delay `d`,
from 0.
It is [`apply_hazard_effects`](@ref) with those effects, so each column keeps
the sum of its delay.

# Arguments
- `pmf`: the probabilities of the delays `0:D`, or a matrix with such a vector
  in each column, one for each date.
- `effects`: the effect of each date, from the first event to the last delay of
  the last one, so `n + D` of them for `n` dates.

# Examples
```jldoctest
using ModifiedDistributions

# Three dates with delays of 0 to 2 days, and fewer reports on day 3.
effects = [0.0, 0.0, -1.0, 0.0, 0.0]
round.(
    ModifiedDistributions.apply_date_effects([0.5, 0.3, 0.2], effects);
    digits = 4
)

# output

3×3 Matrix{Float64}:
 0.5  0.5     0.2689
 0.3  0.1778  0.4386
 0.2  0.3222  0.2924
```

# See also
- [`apply_hazard_effects`](@ref): an effect for each delay.

## `apply_hazard_effects`



Modify a delay through its discrete-time hazard, with an effect on each delay.

`apply_hazard_effects(pmf, effects)` adds `effects` to the hazard of the delay
on the logit scale and works out the probabilities again,

```math
\operatorname{logit}(h^{*}_d) = \operatorname{logit}(h_d) + \eta_d,
```

the epinowcast logit-hazard model.
A positive effect brings reports forward to that delay, and a negative one puts
them off to later ones.
Whatever is still to be reported by the last delay is reported on it, so the
last effect changes nothing.
An effect of `-Inf` closes a day, and its reports spread over the later days in
the usual proportions.
Holding them until the next open day is another model, which this is not.
A day with a chance of exactly zero is taken as fixed: its result is zero, and
so is the gradient of that result.

`pmf` can sum to less than one, when some events are never reported.
The effects then act on the events that are, and the result keeps the sum: they
move reports in time and never change how many there are.
A delay cut at a longest day also sums to less than one, and loses its tail
unless you put it on the last day first:

```julia
pmf[end] += 1 - sum(pmf)
```

A sum of zero or above one is an `ArgumentError`.
Apply a share that can be zero to the result instead, because the masses no
longer say what the delay was.

With a matrix of effects, each column is a date and gives a column of the
result.
`pmf` is then one delay for all the dates, or a matrix with a delay in each
column, such as the result of an earlier call.
Effects by delay, place and date, or with more dimensions still, work the same
way, and the result has their shape.
`pmf` is then one delay for all, or an array of that shape.

# Arguments
- `pmf`: the probabilities of the delays `0:D`, or an array of the shape of
  `effects`.
- `effects`: the additive logit-hazard effects ``\eta_d``, one for each delay,
  or an array whose first dimension is the delay. Use zeros for no modification.

# Examples
```jldoctest
using ModifiedDistributions

pmf = [0.2, 0.3, 0.3, 0.2]
# A positive early-delay effect speeds reporting at short delays.
effects = [0.8, 0.4, 0.0, 0.0]
round.(ModifiedDistributions.apply_hazard_effects(pmf, effects); digits = 4)

# output

4-element Vector{Float64}:
 0.3575
 0.3035
 0.2034
 0.1356
```

A second date has no effects, so it keeps the baseline.

```jldoctest
using ModifiedDistributions

pmf = [0.2, 0.3, 0.3, 0.2]
effects = [0.8 0.0; 0.4 0.0; 0.0 0.0; 0.0 0.0]
round.(ModifiedDistributions.apply_hazard_effects(pmf, effects); digits = 4)

# output

4×2 Matrix{Float64}:
 0.3575  0.2
 0.3035  0.3
 0.2034  0.3
 0.1356  0.2
```

# See also
- [`apply_date_effects`](@ref): an effect for each date and not each delay.
- [`delay_hazard`](@ref), [`hazard_to_pmf`](@ref): the hazard <-> PMF maps.

## `combine_weights`



Combine constructor weight with observation weight using dispatch-based rules.

Weight combination rules:
- `missing, missing → missing` (both missing means no weight)
- `w1, missing → w1` (use constructor weight)
- `missing, w2 → w2` (use observation weight)
- `w1, w2 → w1 * w2` (multiply weights)

# Vector Extensions

For Product distributions, additional methods handle vectorised weight
combinations:
- `Vector, Vector → combine_weights.(vector1, vector2)` (element-wise
  combination)
- `Vector, missing → Vector` (keep constructor weights)
- `Vector, scalar → [combine_weights(w, scalar) for w in Vector]` (broadcast
  scalar)

# Arguments
- `constructor_weights`: the weight (or vector of weights) given to
  [`weight`](@ref), or `missing`.
- `obs_weight`: the weight supplied with the observation, or `missing`.

# Examples
```jldoctest
using ModifiedDistributions

(
    ModifiedDistributions.combine_weights(2.0, 3.0),
    ModifiedDistributions.combine_weights(2.0, missing),
    ModifiedDistributions.combine_weights(missing, missing),
    ModifiedDistributions.combine_weights([1.0, 2.0], 3.0),
)

# output

(6.0, 2.0, missing, [3.0, 6.0])
```

## `conditioned_on`



Condition a distribution on an event.

`conditioned_on(d, pred)` is the law of `X ~ d` given `pred(X)`.
Draws are rejection samples; `logpdf` needs the probability of the event as
`prob`, either a number or a function of the base law (so it moves with fitted
parameters); see [`ConditionedOn`](@ref).

# Arguments
- `d`: the base distribution.
- `pred`: a function from a value to `true` or `false`.

# Keyword Arguments
- `prob`: the probability of the event under `d`, a number or a function of
  `d`. Needed by `logpdf`.
- `max_tries`: the most draws `rand` tries before it gives up; default `1000`.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = conditioned_on(Exponential(2.0), x -> x > 1.0; prob = b -> ccdf(b, 1.0))
round(logpdf(d, 2.0), digits = 4)

# output

-1.1931
```

See also: [`ConditionedOn`](@ref)

## `cumulative`



Accumulate a distribution's forward count series.

`cumulative(d)` is [`series_transform`](@ref) with a running-sum op intended
for a downstream count series, giving cumulative counts (cumulative
incidence, cumulative deaths). Transparent to `logpdf`. For count-series
convolutions directly, apply `cumsum(Convolution(...)(x))` with
[ComposableRecurrences.jl](https://github.com/EpiAware/ComposableRecurrences.jl).

# Arguments
- `d`: the inner distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = cumulative(Gamma(2.0, 1.0))
logpdf(d, 2.0) == logpdf(Gamma(2.0, 1.0), 2.0)

# output

true
```

# See also
- [`series_transform`](@ref): the generic forward transform
- [`thin`](@ref): a fixed forward factor

## `delay_hazard`



Discrete-time reporting hazard of a delay PMF.

`delay_hazard(pmf)` converts a delay probability-mass vector `pmf` (the
probability of report at each delay ``d = 0, 1, \dots, D``) to the discrete-time
hazard vector ``h``,

```math
h_d = \frac{p_d}{1 - \sum_{d' < d} p_{d'}},
```

the conditional probability of report at delay ``d`` given no report by delay
``d - 1``. The final hazard is clamped to one (``h_D = 1``) so a PMF that does
not sum to one over the truncated grid is treated as fully reported by the
maximum delay.

The last hazard is always one, so its logit is infinite and
`logit.(delay_hazard(pmf))` has a `NaN` gradient.
To add effects on the logit scale use [`apply_hazard_effects`](@ref), or leave
the last hazard out.

The reduction is a cumulative sum and a divide, seeded from the input element
type, so `Dual`/tracked numbers propagate and the hazard differentiates under
AD.

# Arguments
- `pmf`: the delay PMF over the grid `0:D`.

# Examples
```jldoctest
using ModifiedDistributions

pmf = [0.2, 0.3, 0.3, 0.2]
round.(ModifiedDistributions.delay_hazard(pmf); digits = 4)

# output

4-element Vector{Float64}:
 0.2
 0.375
 0.6
 1.0
```

# See also
- [`hazard_to_pmf`](@ref): the inverse map (hazard -> PMF).
- [`apply_hazard_effects`](@ref): add logit-scale per-bin effects.

## `effective_intensity`


Return the effective intensity of a declared factor within a composed tree.

The node at `path`'s declared thin factor ([`get_factor`](@ref)), scaled by the probability
its active period is reached and by the fraction of its kernel mass
surviving the competing components above it in the tree. Equivalent to
hand-integrating the component-resolved sub-density, but read straight off
the tree. Needs ComposedDistributions.jl loaded to descend a non-empty
`path`; an empty `path` reads `tree` itself, needing no tree machinery.

A `Resolve`/`Compete` ancestor discounts the reach by its branch
probability. A `Sequential`/`Parallel`/`Choose` ancestor passes straight
through with no discount. Every `Sequential`/`Parallel` child always
executes, and a `Choose` alternative is picked by the data rather than a
modelled probability. Do not sum `effective_intensity` across a `Choose`
node's alternatives to get a combined intensity: only one alternative
applies per record, so a caller summing over them double-counts.

# Arguments
- `tree`: the composed tree (or a bare node) to read.
- `path`: a tuple of edge names, the same form `update`/
  `prune`/`splice` accept, from `tree` down to the node whose
  factor to read.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

node = thin(Gamma(2.0, 1.0), 0.3)
effective_intensity(node, ())

# output

0.3
```

# See also
- [`get_factor`](@ref): the plain declared factor (no tree context).
- [`thin_factors`](@ref): the thin factors of every layer.

## `gate`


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

## `get_breaks`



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

## `get_dist`



Extract the underlying distribution from an affine-transformed distribution.

Returns the inner distribution before the affine transform was applied.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = affine(LogNormal(1.5, 0.5); scale = 2.0)
get_dist(d)

# output

LogNormal distribution
Parameters:
  μ = 1.5
  σ = 0.5
```



Extract the underlying distribution from a weighted distribution.

Returns the base distribution before weighting was applied.



Extract the underlying distribution from a forward-transformed distribution.

Returns the inner distribution before the forward op (`thin`, `cumulative`,
...) was applied.



Extract the underlying distribution from a hazard-modified distribution.

Returns the base distribution before the modification was applied.

## `get_effect`



Return the hazard effect of a [`Modified`](@ref) distribution.

The hazard modification on the link scale (see [`modify`](@ref)). It is a
scalar, a callable `effect(t)`, or a per-bin vector for a discrete base,
returned as stored.

# Arguments
- `d`: a [`Modified`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = modify(LogNormal(1.5, 0.5), log(0.5); link = log)
round(ModifiedDistributions.get_effect(d); digits = 4)

# output

-0.6931
```

# See also
- [`get_link`](@ref): the hazard link.

## `get_factor`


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

## `get_link`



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

identity
```

# See also
- [`get_effect`](@ref): the hazard effect.

## `get_multipliers`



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

## `get_op`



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

## `get_prob`



Return the detection probability function of a [`TimeThinned`](@ref)
distribution.

The function `p(t)` giving the probability that an event at time `t` is
observed.

# Arguments
- `d`: a [`TimeThinned`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = thin(Exponential(2.0), t -> 0.5)
ModifiedDistributions.get_prob(d)(3.0)

# output

0.5
```

# See also
- [`get_dist`](@ref): the base distribution.

## `get_rate`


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

## `get_scale`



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

## `get_shift`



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

## `get_weight`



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

## `has_batched_method`



Whether `f(dist, xs)` for a vector `xs` shares work between the points.

`has_batched_method(f, dist)` is `false` unless a law says otherwise.
A modifier then calls `f` once for each point.
A law that is integrated numerically can use one integral for a whole vector,
and a modifier around it passes the vector on.
Add a method for a law of your own that does this.

# Arguments
- `f`: `logpdf`, `pdf`, `cdf` or another function of a law and a point.
- `dist`: the law.

# Examples
```jldoctest
using ModifiedDistributions, Distributions
using ModifiedDistributions: has_batched_method

numeric = modify(Gamma(2.0, 1.0), t -> 0.1 * t)
has_batched_method(logpdf, Gamma(2.0, 1.0)), has_batched_method(logpdf, numeric)

# output

(false, true)
```

## `has_fixed_multipliers`



Whether the multipliers of a [`PiecewiseEffect`](@ref) are not parameters.

`has_fixed_multipliers(effect)` is `true` for the effect of a [`gate`](@ref),
where only the breaks can be fitted.

# Arguments
- `effect`: a `PiecewiseEffect`, as [`get_effect`](@ref) returns it.

# Examples
```jldoctest
using ModifiedDistributions, Distributions
using ModifiedDistributions: get_effect, has_fixed_multipliers

window = gate(Gamma(2.0, 1.0), 1.0, 3.0)
step = modify(
    Gamma(2.0, 1.0),
    piecewise_effect(; breaks = [1.0], multipliers = [1.0, 0.5])
)
map(has_fixed_multipliers ∘ get_effect, (window, step))

# output

(true, false)
```

## `hazard_link`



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

## `hazard_to_pmf`



Delay PMF reconstructed from a discrete-time hazard.

`hazard_to_pmf(h)` is the inverse of [`delay_hazard`](@ref): given a hazard
vector ``h`` over delays ``0, 1, \dots, D`` it returns the report-probability
PMF,

```math
p_0 = h_0, \qquad p_d = \left(1 - \sum_{d' < d} p_{d'}\right) h_d.
```

With ``h_D = 1`` the returned PMF sums to one. The reduction carries a running
survival term, seeded from the input element type, so `Dual`/tracked hazards
propagate under AD.

# Arguments
- `h`: the discrete-time hazard over the grid `0:D`, each entry in ``[0, 1]``.

# Examples
```jldoctest
using ModifiedDistributions

pmf = [0.2, 0.3, 0.3, 0.2]
h = ModifiedDistributions.delay_hazard(pmf)
round.(ModifiedDistributions.hazard_to_pmf(h); digits = 4)

# output

4-element Vector{Float64}:
 0.2
 0.3
 0.3
 0.2
```

# See also
- [`delay_hazard`](@ref): the forward map (PMF -> hazard).
- [`apply_hazard_effects`](@ref): add logit-scale per-bin effects.

## `is_defective`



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

## `modify`


Modify the hazard of a distribution through a link.

`modify(d, effect; link = log)` returns a [`Modified`](@ref) distribution
whose hazard is ``h^{*}(t) = g^{-1}(g(h(t)) + \text{effect}(t))``, where `g` is
the `link` (`log` for proportional hazards, `identity` for additive hazards).
With the default `log` link the hazard is multiplied by `exp(effect)`, so
`log(0.5)` halves it and an effect of `0.5` raises it by 65%.
With `identity` the effect is added to the hazard, in events per unit of time.
The support stays that of `d`: an added hazard stops at its end, so a base
that may never happen can still never happen.
The modification is instantiated lazily, so the result composes everywhere a
`UnivariateDistribution` does.

The `effect` widens beyond a scalar: it is a scalar, a callable `effect(t)`, or
a per-bin `AbstractVector` (a time-varying hazard). The evaluation path is
chosen by dispatch:

- a scalar effect on a continuous base with the `log` link (or the `identity`
  link) uses a closed form. The identity link accepts a *negative* effect too,
  modelling the clamped hazard ``\max(h(t) + \beta, 0)`` whose survival is
  reconstructed exactly from the base cumulative hazard (no quadrature); it
  needs a base with a finite lower support bound `m`;
- a per-bin vector effect requires a discrete base and reshapes each delay
  bin's reporting hazard on the link scale, reconstructing the PMF exactly, for
  any link (including `logit` or a custom `hazard_link`).
  It needs one effect for each point of the base. A base with no end, such as a
  `Poisson`, stops at the last effect given, and that point takes all the
  probability that is left, so its own effect changes nothing.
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
d = modify(LogNormal(1.5, 0.5), log(0.5); link = log)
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

## `occurrence_probability`



Return the total probability mass a [`Modified`](@ref) law holds.

`1` for a proper law; below `1` for a sub-stochastic (defective) law, where a
negative additive-hazard effect (or a clamped numeric hazard modification) has
left part of the base's mass escaping past the support. The complementary
`ccdf` reports the residual deficit consistently: `ccdf(d, x)` converges to
`1 - occurrence_probability(d)` as `x` grows through the support.
Sampling a defective law with `rand(rng, d)` returns `missing` with that
probability, and a batch `rand(rng, d, n)` is then a
`Vector{Union{Missing, Float64}}`.

With a negative effect on the log link, this has no finite derivative where
every event of the base occurs, so a gradient there can be `Inf` or `NaN`.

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

## `piecewise_effect`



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

## `series_transform`


Map a distribution's convolved count series through a forward op.

`series_transform(d, op)` carries `op` (a [`thin`](@ref)/[`cumulative`](@ref) op or any
callable `series -> series`) intended for the series a downstream convolution
layer produces. Transparent to `logpdf`. Prefer [`thin`](@ref) /
[`cumulative`](@ref) for the common cases; use `series_transform` for an
arbitrary deterministic series map. Named `series_transform` so it does not
clash with `DataFrames.transform`.

# Arguments
- `d`: the inner distribution.
- `op`: a forward op or a callable `series -> series`.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = series_transform(Gamma(2.0, 1.0), s -> 0.5 .* s)
logpdf(d, 2.0) == logpdf(Gamma(2.0, 1.0), 2.0)

# output

true
```

# See also
- [`thin`](@ref), [`cumulative`](@ref): specialised forward transforms

## `shift_effect`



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

## `thin`



Thin a distribution by a probability `p`: the event occurs with probability `p`.

`thin(d, p)` carries a fixed factor `p ∈ [0, 1]` (e.g. ascertainment of cases,
the infection fatality ratio for deaths). The thinned law is defective, with
the standard convention for a law that holds less than unit mass:

- [`occurrence_probability`](@ref) is `p` times that of `d`, so `is_defective`
  is `true` for `p < 1`, and `cdf(d, Inf) == p`;
- `pdf` and `cdf` are `p` times those of `d`, and `logpdf` is
  `log(p) + logpdf(d)`;
- `rand` returns `missing` with probability `1 - p`, and a batch draw is then a
  `Vector{Union{Missing, Float64}}`;
- `quantile` and `invlogccdf` are undefined above the mass `p` and throw a
  `DomainError` there.

`censored(thin(d, p); upper)` records an event that never happens as the limit,
so its draws and quantiles are never missing.

The same factor scales a downstream count series (`gain = p` on `Convolution`
or `Recurrence` in
[ComposableRecurrences.jl](https://github.com/EpiAware/ComposableRecurrences.jl)),
so a kernel built from a thinned law sums to `p` times that of `d`.
To score a record with a weight and leave the law unchanged, use
[`weight`](@ref) instead.
A function `p` of the event time gives a [`TimeThinned`](@ref) law with density
`p(t) * pdf(d, t)`.

# Arguments
- `d`: the inner distribution.
- `p`: the thinning probability in ``[0, 1]``.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = thin(LogNormal(1.5, 0.5), 0.3)
(occurrence_probability(d), is_defective(d), cdf(d, Inf))

# output

(0.3, true, 0.3)
```

# See also
- [`series_transform`](@ref): the generic forward transform
- [`cumulative`](@ref): cumulative-sum a series
- [`weight`](@ref): score a record with a weight and leave the law unchanged



Thin a distribution by a detection probability that depends on the event time.

`thin(d, p)` with a function `p` gives a defective law with density
`p(t) * pdf(d, t)`; see [`TimeThinned`](@ref).
The probability must stay in ``[0, 1]``.
It is integrated numerically, which is accurate for a function that is smooth
over the spread of `d`.
For a probability that jumps or holds for a short window, use
`thin(d, breaks, probabilities)`, which is exact.

# Arguments
- `d`: a continuous distribution.
- `p`: a function of the event time returning a probability in ``[0, 1]``.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = thin(Exponential(2.0), t -> 0.5)
round(occurrence_probability(d); digits = 6)

# output

0.5
```



Thin a distribution by a detection probability that is constant between
breakpoints.

`thin(d, breaks, probabilities)` gives a defective law with density
`p(t) * pdf(d, t)`, where `p` is `probabilities[i]` on the `i`-th segment (see
[`PiecewiseProbability`](@ref)).
The mass, `cdf` and `ccdf` are exact.
The breaks and the probabilities are parameters, so a fit can estimate them.
A break at `Inf` is never reached, and several can be, so a period that does not
happen is one from `Inf` to `Inf`.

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

## `thin_factors`



The `thin` factors of a distribution, outermost first, as a tuple.

Every `thin` layer reachable through nested wrappers (`affine`, `weight`,
`modify`, `thin`) contributes one factor, so a `thin` buried under another
wrapper is not lost.
A distribution with no `thin` layer gives the empty tuple.
This is the one accessor that the thin product (`prod(thin_factors(d))`) and
the parameter-table rows of nested thin layers are derived from.

# Arguments
- `d`: a (possibly wrapped) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions
using ModifiedDistributions: thin_factors

thin_factors(thin(thin(Gamma(2.0, 1.0), 0.4), 0.7))

# output

(0.7, 0.4)
```

See also: [`thin`](@ref)

## `thin_layer_key`



Name of the `i`-th thin factor among `n` nested `thin` layers.

Layers are numbered from the outermost (`i = 1`) inwards.
A single layer keeps the plain name `:thin`.
Two or more layers are named `:thin_1`, `:thin_2`, and so on, so that none of
the factors is dropped or overwritten when the leaf is written to a table.

# Arguments
- `i`: the layer index, `1` for the outermost.
- `n`: the number of nested thin layers.

# Examples
```jldoctest
using ModifiedDistributions

(ModifiedDistributions.thin_layer_key(1, 1),
    ModifiedDistributions.thin_layer_key(2, 3))

# output

(:thin, :thin_2)
```

## `tilt`



Tilt a continuous distribution exponentially: the density is proportional to
`pdf(d, t) * exp(rate * t)`.

A negative rate shifts mass to earlier times, a positive rate to later ones.
`Gamma`, `Exponential` and `Normal` bases stay in their own family:
`tilt(Gamma(a, θ), r)` is `Gamma(a, θ / (1 - r θ))`.
Other continuous bases return a [`Tilted`](@ref), with the normalising
constant from the base's moment generating function or, where it has none, a
numeric integral.
A rate at which the moment generating function is not finite throws a
`DomainError`.
For a tail heavier than exponential, such as that of a `LogNormal`, that is
every positive rate, so truncate such a base before tilting it upwards.
Tilting a tilted distribution adds the two rates.

The `cdf` of the `Gamma` this returns has no derivative in its parameters, as
for any `Gamma` in Distributions, so take gradients through
`EpiAwareADTools.cdf_ad_safe(d, x)`. The `logpdf` and the other tilted laws need
nothing special.

# Arguments
- `dist`: a continuous distribution.
- `rate`: the tilt; the density is scaled by `exp(rate * t)`.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = tilt(Gamma(2.5, 2.0), -0.15)
(shape(d), round(scale(d); digits = 4))

# output

(2.5, 1.5385)
```

See also: [`Tilted`](@ref)

## `weight`



Create a weighted distribution where the log-probability is scaled by `w`.

A `Weighted` distribution will contribute `w * logpdf(dist, x)` to the
log-probability when evaluating `logpdf(weighted_dist, x)`.
The result is a distribution that samples as `dist` does, so a model that uses
it can still simulate.

A weight belongs to the whole distribution of a record, so apply it last.
Every modifier, and `truncated` and `censored`, keeps it on the outside.
A `MixtureModel` with a weighted part is refused when every part is a modified
or weighted law.
A plain law beside a weighted one cannot be caught, and the `logpdf` of that
mixture is wrong with no error, so weight the mixture instead.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# For aggregated count data
y_obs = 3.5  # Observed value
n_count = 25  # Number of times this value was observed

d = Normal(2.0, 1.0)
weighted_d = weight(d, n_count)

# Weighted log-probability calculation
weighted_logpdf = logpdf(weighted_d, y_obs)
weighted_logpdf ≈ n_count * logpdf(d, y_obs)

# output

true
```


Create a product distribution of weighted distributions, each with a different
weight.

A `Product` distribution of `Weighted` distributions suitable for vectorised
observations.

# Arguments
- `dist`: The univariate distribution to be replicated and weighted for each observation
- `weights`: Vector of weights to apply to each copy of the distribution

# Examples
```jldoctest
using ModifiedDistributions, Distributions

y_obs = [3.5, 4.2, 3.8]  # Observed values
n_counts = [25, 10, 15]  # Counts for each observation

d = Normal(2.0, 1.0)
weighted_dists = weight(d, n_counts)

# Weighted log-probability calculation
weighted_logpdf = logpdf(weighted_dists, y_obs)
weighted_logpdf ≈ sum(n_counts .* logpdf.(d, y_obs))

# output

true
```

# See also
- [`Weighted`](@ref): The underlying weighted distribution type



Create a weighted distribution with missing constructor weight.

Useful for creating distributions where weights will be provided at observation
time. Uses `missing` as constructor weight, enabling observation weight to be
used directly.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = Normal(2.0, 0.5)

# Create weighted distribution with missing constructor weight
weighted_dist = weight(d)

# Weight provided at observation time via joint observations
round(logpdf(weighted_dist, (value = 3.5, weight = 25)); digits = 4)

# output

-118.1448
```

## `with_effect`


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
