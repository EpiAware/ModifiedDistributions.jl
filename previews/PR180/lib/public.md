# Public API — ModifiedDistributions.jl

    ModifiedDistributions

Unary modifiers that wrap one univariate distribution (either a
`Distributions.UnivariateDistribution` or any object implementing the
univariate interface): an affine transform ([`affine`](@ref)), a likelihood
weight ([`weight`](@ref)), and forward-series transforms ([`thin`](@ref) /
[`cumulative`](@ref)). Also owns the generic [`get_dist`](@ref) unwrap protocol.

When ComposedDistributions.jl is loaded, a package extension additionally lets
the modifier verbs apply across a composed `Sequential` chain by modifying the
univariate scalar the chain observes (its convolved total).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = affine(LogNormal(1.5, 0.5); scale = 2.0, shift = 1.0)
wd = weight(d, 10.0)
get_dist(wd) === d

# output

true
```

## `AbstractModifiedDistribution`


Supertype of the single-base modifier leaves that wrap one inner distribution
and modify it: [`Affine`](@ref), [`Weighted`](@ref), [`Transformed`](@ref),
[`Modified`](@ref). CensoredDistributions' `TimeChange` and `Shared` leaves
stay upstream until the migration (CensoredDistributions#343) lands.
Parametric on variate form for symmetry with the upstream hierarchy.

Required methods a concrete subtype implements (the leaf interface):

- an inner base reachable as `.dist` (the default `show` accessor; override
  `ModifiedDistributions._modified_inner` if stored elsewhere) and via
  [`get_dist`](@ref);
- the univariate interface (`pdf` / `logpdf` / `cdf` / `quantile` /
  `minimum` / `maximum` / `insupport` / `params`), forwarded or specialised;
- optionally `Base.show`; the default below prints `Name(inner)`.

The `free_leaf` / `rewrap_leaf` round-trip verbs are ComposedDistributions.jl's
generics, so they are not part of this package's contract. Their methods for
modifier leaves live in this package's own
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

For a discrete inner distribution, the probability mass moves to the rescaled
lattice without the Jacobian term: `P(Y = y) = P(X = (y - shift) / scale)`.

`Affine` is a `UnivariateDistribution` with the value support of the inner
distribution, so it works anywhere a distribution is expected.

# See also
- [`affine`](@ref): constructor function

## `CumulativeOp`



The forward op carried by [`cumulative`](@ref): accumulate a downstream
count series with a running sum.

# See also
- [`cumulative`](@ref): the constructor verb.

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
general link takes the numeric cumulative-hazard path, enabled by loading a
quadrature backend (`using QuadGK`).

# See also
- [`modify`](@ref): the verb that builds a [`Modified`](@ref) distribution.

## `IdentityLink`

    IdentityLink

The identity link (additive hazards): `g = g⁻¹ = identity`.

`IdentityLink` adds to the cumulative hazard from the support minimum `m`,
``S^{*}(t) = S(t)\,e^{-\beta (t - m)}``, the additive-hazards form. A
non-negative effect uses that closed form; a negative effect can push the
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

Modified distribution
Parameters:
  dist   = Exponential(1.0)
  effect = 0.5
  link   = IdentityLink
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

Modified distribution
Parameters:
  dist   = Exponential(1.0)
  effect = 0.5
  link   = LogLink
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

Modified distribution
Parameters:
  dist   = DiscreteNonParametric([0, 1, 2, 3, 4], [0.2, 0.2, 0.2, 0.2, 0.2])
  effect = [0.3, 0.3, 0.3, 0.3, 0.3]
  link   = LogitLink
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
  uses ``S^{*}(t) = S(t)\,e^{-\beta (t - m)}``; a negative effect uses the
  clamped hazard ``h^{*}(t) = \max(h(t) + \beta, 0)``, whose cumulative
  hazard is summed exactly from the base's own cumulative hazard between the
  clamp knots (no quadrature);
- discrete base, per-bin vector effect: exact per-bin PMF reconstruction
  through the discrete-time reporting hazard, for any link;
- continuous base, callable `effect(t)` (any link) or a scalar effect under a
  general link: the modified cumulative hazard
  ``H^{*}(t) = \int_m^t \max(g^{-1}(g(h(u)) + \text{effect}(u)), 0)\,du``
  has no closed form and takes the numeric path, evaluated by quadrature. The
  `Modified` constructs freely, but evaluating it needs a quadrature backend
  loaded (`using QuadGK`, supplied by `ModifiedDistributionsQuadGKExt`);
  without one it throws an `ArgumentError` pointing at the backend.

Every link works on a *discrete* base through the per-bin reconstruction.

# Fields
- `dist`: the base distribution whose hazard is modified.
- `effect`: the hazard modification (a scalar, a callable `effect(t)`, or a
  per-bin vector for a discrete base).
- `link`: the hazard link `g` and its inverse.

# See also
- [`modify`](@ref): the constructor verb.

## `ThinOp`



The forward op carried by [`thin`](@ref): multiply a downstream count
series by a fixed factor (thinning / rescaling of expected counts).
`factor` is the public field, so downstream packages can dispatch on
`Transformed{D, <:ThinOp}` and read or rebuild the factor.

# See also
- [`thin`](@ref): the constructor verb.

## `Transformed`



A distribution carrying a forward-transform op, intended for a count series a
downstream convolution layer produces. Transparent to `logpdf` and to every
other distribution method (they delegate to the inner distribution). Construct
with the generic [`series_transform`](@ref) or the specialised [`thin`](@ref) /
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

## `apply_hazard_effects`



Modify a delay PMF through its discrete-time hazard with additive logit effects.

`apply_hazard_effects(pmf, effects)` reshapes a baseline delay `pmf` by adding
`effects` to its hazard on the logit scale and reconstructing the PMF,

```math
\operatorname{logit}(h^{*}_d) = \operatorname{logit}(h_d) + \eta_d, \qquad
p^{*} = \operatorname{hazard\_to\_pmf}(h^{*}),
```

the epinowcast logit-hazard model: a positive effect speeds reporting at that
delay and the returned PMF is the modified per-reference-date delay
distribution. The maximum-delay hazard stays one, so ``p^{*}`` sums to one.

The map is `logit -> add -> logistic -> reconstruct`, all AD-safe arithmetic, so
`Dual`/tracked `effects` differentiate through.

# Arguments
- `pmf`: the baseline delay PMF over the grid `0:D`.
- `effects`: the additive logit-hazard effects ``\eta_d``, one per delay, same
  length as `pmf`. Use zeros for no modification.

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

# See also
- [`delay_hazard`](@ref), [`hazard_to_pmf`](@ref): the hazard <-> PMF maps.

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

The node at `path`'s declared [`intensity`](@ref), scaled by the probability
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
- `path`: a tuple of edge names, the same form [`update`](@ref)/
  [`prune`](@ref)/[`splice`](@ref) accept, from `tree` down to the node whose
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
- [`intensity`](@ref): the plain declared-factor reader (no tree context).

## `get_dist`



Extract the underlying distribution from a wrapped distribution type.

This protocol provides a consistent interface for extracting the core
distribution from the modifier wrappers in this package (and any downstream
wrapper that adds a method). For unwrapped distributions, it returns the
distribution unchanged.

# Arguments
- `d`: A distribution or wrapped distribution.

# Returns
The underlying distribution. For base distributions, returns `d` unchanged.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# Base distribution - returns unchanged
d1 = Normal(0, 1)
get_dist(d1)

# Affine-transformed distribution
d2 = affine(LogNormal(1.5, 0.5); scale = 2.0)
get_dist(d2)

# output

LogNormal distribution
Parameters:
  μ = 1.5
  σ = 0.5
```



Extract the underlying distribution from an affine-transformed distribution.

Returns the inner distribution before the affine transform was applied.



Extract the underlying distribution from a weighted distribution.

Returns the base distribution before weighting was applied.



Extract the underlying distribution from a forward-transformed distribution.

Returns the inner distribution before the forward-transform op was attached.



Extract the underlying distribution from a hazard-modified distribution.

Returns the base distribution before the hazard modification was applied.



Extract the component distributions from a product distribution.

Returns a vector containing the underlying distribution of each component,
so `get_dist_recursive` can unwrap vectorised forms such as
`weight(dist, weights)`.

# Note
Unlike the other `get_dist` methods this returns a vector of distributions
rather than a single distribution.

## `get_dist_recursive`



Recursively extract the underlying distribution from nested wrapper types.

This function keeps applying `get_dist` until it reaches a distribution that
doesn't have a specialised method, meaning no further unwrapping is possible.

# Arguments
- `d`: A distribution or nested wrapped distribution.

# Returns
The deeply underlying distribution after all unwrapping is complete.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# Single wrapper - same as get_dist
wd = weight(LogNormal(1.5, 0.75), 2.0)
get_dist_recursive(wd)

# Nested wrappers
nested = weight(affine(Normal(0, 1); scale = 2.0), 3.0)
get_dist_recursive(nested)

# Base distribution - returns unchanged
get_dist_recursive(Normal(0, 1))

# output

Normal distribution
Parameters:
  μ = 0.0
  σ = 1.0
```

# Note
For a wrapper that unwraps to a vector of components, this function applies
recursive extraction to each component, potentially returning mixed types of
underlying distributions.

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

d = modify(LogNormal(1.5, 0.5), -log(2.0); link = log)
round(ModifiedDistributions.get_effect(d); digits = 4)

# output

-0.6931
```

# See also
- [`get_link`](@ref): the hazard link.

## `get_factor`



Return the multiplicative factor of a [`ThinOp`](@ref).

The fixed factor a [`thin`](@ref) op multiplies into a count series. Combine
with [`get_op`](@ref) to read a [`Transformed`](@ref)'s thinning factor without
reaching struct fields.

# Arguments
- `op`: a [`ThinOp`](@ref).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = thin(LogNormal(1.5, 0.5), 0.3)
ModifiedDistributions.get_factor(ModifiedDistributions.get_op(d))

# output

0.3
```

# See also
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

IdentityLink
```

# See also
- [`get_effect`](@ref): the hazard effect.

## `get_op`



Return the forward op of a [`Transformed`](@ref) distribution.

The op applied to a downstream count series — a [`ThinOp`](@ref), a
[`CumulativeOp`](@ref), or any callable `series -> series` (see
[`series_transform`](@ref)).

# Arguments
- `d`: a [`Transformed`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = thin(LogNormal(1.5, 0.5), 0.3)
ModifiedDistributions.get_op(d)

# output

ModifiedDistributions.ThinOp{Float64}(0.3)
```

# See also
- [`get_factor`](@ref): the factor of a [`ThinOp`](@ref).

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

## `hazard_link`



Wrap a link and its inverse as a [`HazardLink`](@ref).

The link `g` maps a hazard onto the scale the additive `effect` acts on, and
`invlink` maps back. Use the built-in [`LogLink`](@ref) or
[`IdentityLink`](@ref) for the analytic choices; this constructor is for a
user-supplied invertible callable. A general link takes the numeric
cumulative-hazard path, so [`modify`](@ref) with one needs a quadrature backend
(`using QuadGK`) to evaluate.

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

## `intensity`



Return the declared intensity (expected-count factor) a [`thin`](@ref) node
carries.

The same factor [`get_factor`](@ref)`(`[`get_op`](@ref)`(d))` reads, under a
name of its own so "declared" is a first-class idea, distinguishable from
[`effective_intensity`](@ref)'s derived quantity. Errors clearly for any node
with no declared factor (a plain distribution, or a [`Transformed`](@ref)
carrying a [`CumulativeOp`](@ref) or a bare callable op).

# Arguments
- `d`: a [`thin`](@ref) node (a [`Transformed`](@ref) carrying a
  [`ThinOp`](@ref)).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

node = thin(Gamma(2.0, 1.0), 0.3)
intensity(node)

# output

0.3
```

# See also
- [`effective_intensity`](@ref): the same factor scaled by tree context.

## `is_defective`



Report whether a [`Modified`](@ref) law is sub-stochastic (defective).

`true` when [`total_mass`](@ref)`(d) < 1`.

# Arguments
- `d`: a [`Modified`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = modify(Exponential(1.0), -0.5; link = ModifiedDistributions.IdentityLink)
is_defective(d)

# output

false
```

# See also
- [`total_mass`](@ref): the mass the law actually holds.

## `modify`


Modify the hazard of a distribution through a link.

`modify(d, effect; link = log)` returns a [`Modified`](@ref) distribution
whose hazard is ``h^{*}(t) = g^{-1}(g(h(t)) + \text{effect}(t))``, where `g` is
the `link` (`log` for proportional hazards, `identity` for additive hazards).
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
  any link (including `:logit` or a user callable);
- a callable `effect(t)` on a continuous base (any link), or a scalar effect
  under a general link, is time-varying and takes the numeric cumulative-hazard
  path. It constructs freely, but evaluating it needs a quadrature backend
  loaded (`using QuadGK`); without one it throws an `ArgumentError` naming the
  backend.

A general link (a custom [`hazard_link`](@ref)) on a continuous base takes the
same numeric path. The `:logit` link is a probability link for a discrete base;
on a continuous base, whose hazard is a rate that can exceed one, use a rate
link (`log`, `identity`, or a custom `hazard_link`).

# Arguments
- `d`: the base distribution (continuous for a scalar/callable effect, discrete
  for a per-bin vector effect).
- `effect`: the hazard modification — a scalar, a callable `effect(t)`, or a
  per-bin vector on a discrete base.

# Keyword Arguments
- `link`: the hazard link. The functions `log` (default) and `identity`, the
  symbols `:log`/`:identity`/`:logit`, or a [`HazardLink`](@ref).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# Proportional hazards: halve the hazard of a LogNormal delay.
d = modify(LogNormal(1.5, 0.5), -log(2.0); link = log)
round(ccdf(d, 2.0); digits = 4)

# Additive hazards: a constant extra hazard (a negative effect is allowed too).
da = modify(LogNormal(1.5, 0.5), 0.2; link = identity)
round(cdf(da, 2.0); digits = 4)

# Discrete-time reporting hazard: a per-bin effect vector on a discrete delay.
grid = collect(0:4)
base = DiscreteNonParametric(grid, fill(0.2, 5))
dr = modify(base, [0.4, 0.2, 0.0, -0.2, 0.0]; link = :logit)
round(sum(pdf(dr, Float64(b)) for b in grid); digits = 4)

# output

1.0
```

# See also
- [`Modified`](@ref): the wrapped type.
- [`hazard_link`](@ref): wrap a custom link pair.



Return the distribution unmodified when the effect is `nothing`.

This lets callers thread an optional hazard effect through
`modify(dist, effect)` and pass `nothing` to mean "no modification": the
distribution is returned unchanged, mirroring `weight(dist, nothing)`.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = LogNormal(1.5, 0.5)
modify(d, nothing) === d

# output

true
```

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

## `thin`



Thin a distribution's forward count by a probability `p`.

`thin(d, p)` is [`series_transform`](@ref) with a fixed factor `p ∈ [0, 1]` intended to
be multiplied into a downstream count series (e.g. ascertainment of cases, the
infection fatality ratio for deaths). Transparent to `logpdf`. `thin(d, nothing)`
returns `d` unchanged. For count-series convolutions directly, pass
`gain = p` on `Convolution` or `Recurrence` in
[ComposableRecurrences.jl](https://github.com/EpiAware/ComposableRecurrences.jl).

# Arguments
- `d`: the inner distribution.
- `p`: the thinning probability in ``[0, 1]``.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = thin(LogNormal(1.5, 0.5), 0.3)
logpdf(d, 2.0) == logpdf(LogNormal(1.5, 0.5), 2.0)

# output

true
```

# See also
- [`series_transform`](@ref): the generic forward transform
- [`cumulative`](@ref): cumulative-sum a series

## `total_mass`



Return the total probability mass a [`Modified`](@ref) law holds.

`1` for a proper law; below `1` for a sub-stochastic (defective) law, where a
negative additive-hazard effect (or a clamped numeric hazard modification) has
left part of the base's mass escaping past the support. The complementary
`ccdf` reports the residual deficit consistently: `ccdf(d, x)` converges to
`1 - total_mass(d)` as `x` grows through the support.

# Arguments
- `d`: a [`Modified`](@ref) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = modify(Exponential(1.0), -0.5; link = ModifiedDistributions.IdentityLink)
total_mass(d) < 1

# output

true
```

# See also
- [`is_defective`](@ref): whether any mass is missing.

## `weight`



Create a weighted distribution where the log-probability is scaled by `w`.

A `Weighted` distribution will contribute `w * logpdf(dist, x)` to the
log-probability when evaluating `logpdf(weighted_dist, x)`.
Unlike an ad hoc `w * logpdf(dist, x)` term in model code, the result is
still a real distribution whose sampling delegates to `dist`, so a
Turing.jl model (or any PPL built on Distributions.jl) that uses it stays a
complete generative model with working prior and posterior-predictive
simulation.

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



Return the distribution unweighted when the weight is `nothing`.

This lets callers thread an optional weight through `weight(dist, w)` and pass
`nothing` to mean "no weight": the distribution is returned unchanged.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = Normal(2.0, 1.0)
weight(d, nothing) === d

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



Create a product distribution of weighted distributions, where each
distribution has its own weight.

A `Product` distribution of `Weighted` distributions suitable for vectorised
observations with different distributions.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

y_obs = [3.5, 4.2, 3.8]  # Observed values
dists = [Normal(2.0, 0.5), Normal(2.5, 0.8), Normal(1.8, 0.6)]
n_counts = [25, 10, 15]  # Counts for each observation
weighted_dists = weight(dists, n_counts)
length(weighted_dists)

# output

3
```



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



Create a product distribution of weighted distributions with missing constructor
weights.

Useful for creating distributions where weights will be provided at observation
time. Each distribution uses `missing` as constructor weight, enabling
observation weight to be used directly.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

y_obs = [3.5, 4.2, 3.8]  # Observed values
dists = [Normal(2.0, 0.5), Normal(2.5, 0.8), Normal(1.8, 0.6)]

# Create weighted distributions with missing constructor weights
weighted_dists = weight(dists)

# Weights provided at observation time via joint observations
round(logpdf(weighted_dists, (values = y_obs, weights = [25, 10, 15])); digits = 4)

# output

-237.1359
```
