# Getting started

Welcome to the `ModifiedDistributions` documentation. This page is the quickstart: what the package is for, how to install it, and a tour of each modifier.

`ModifiedDistributions` provides modifiers for [Distributions.jl](https://github.com/JuliaStats/Distributions.jl) univariate distributions. A modifier is a wrapper around exactly one distribution that changes one behaviour, returning something that still works anywhere a distribution is expected. Modifiers nest freely, and the [`get_dist`](/lib/public#ConvolvedDistributions.get_dist-Tuple{ModifiedDistributions.Affine}) protocol unwraps them again.

## Installation

See the [Installation](/how-to/installation#installation) page for setup, then load the package alongside Distributions.jl:

```julia
using ModifiedDistributions, Distributions
```

## A composed pipeline

Modifiers nest, so a real pipeline stacks several changes on one delay: an intervention that halves the hazard of admission, a half-day reporting lag, and a 60% ascertainment fraction tagged for a downstream count series.

```julia
admission = Gamma(2.0, 1.0)   # baseline infection-to-admission delay

lagged = affine(modify(admission, -log(2.0)); shift = 0.5)
pipeline = thin(lagged, 0.6)
```

```ansi
Transformed distribution
Parameters:
  dist = Affine(Modified(Gamma(2.0, 1.0), -0.6931471805599453; link=LogLink))
  op   = ModifiedDistributions.ThinOp{Float64}(0.6)
```

`pipeline` prints as the nested wrapper it is.

```julia
pipeline
```

```ansi
Transformed distribution
Parameters:
  dist = Affine(Modified(Gamma(2.0, 1.0), -0.6931471805599453; link=LogLink))
  op   = ModifiedDistributions.ThinOp{Float64}(0.6)
```

Each stage compounds the three-day survival: halving the hazard raises it to its square root, and the reporting lag raises it further (day 3 is now effectively day 2.5 post-admission); `thin` then makes the law defective, so only 60% of events occur and the survival never falls below 0.4.

```julia
(baseline_survival = ccdf(admission, 3.0),
    after_intervention = ccdf(modify(admission, -log(2.0)), 3.0),
    after_reporting_lag = ccdf(lagged, 3.0),
    after_thinning = ccdf(pipeline, 3.0))
```

```ansi
(baseline_survival = 0.19914827347145578, after_intervention = 0.44626032029685964, after_reporting_lag = 0.536001394759049, after_thinning = 0.7216008368554294)
```

Unwrapping recovers the baseline delay underneath every layer.

```julia
using ConvolvedDistributions: get_dist_recursive
get_dist_recursive(pipeline) == admission
```

```ansi
true
```

The rest of this page tours each modifier on its own, and the [Extensions](/tutorials/index#Extensions) section below shows what `thin` does once it meets a real count series.

## Affine transforms

[`affine`](/lib/public#ModifiedDistributions.affine) gives the exact change-of-variables distribution of `Y = scale * X + shift`:

```julia
d = affine(LogNormal(1.5, 0.5); scale = 2.0, shift = 1.0)
(mean = mean(d), logpdf = logpdf(d, 5.0), median = quantile(d, 0.5))
```

```ansi
(mean = 11.156838074360163, logpdf = -2.914108658241349, median = 9.963378140676129)
```

The full distribution interface works, including sampling and `ccdf`/`logccdf` computed directly rather than via `1 - cdf`, so upper-tail probabilities stay precise.

## Likelihood weights

[`weight`](/lib/public#ModifiedDistributions.weight) scales the `logpdf` contribution of an observation, which is the standard trick for aggregated or count data. The two numbers printed below match, showing the weighted log-density is exactly 25 times the base:

```julia
base = Normal(2.0, 1.0)
wd = weight(base, 25)  # an observation seen 25 times
(weighted = logpdf(wd, 3.5), manual = 25 * logpdf(base, 3.5))
```

```ansi
(weighted = -51.098463330116815, manual = -51.098463330116815)
```

Weights can also arrive at observation time, or vectorised as a `Product` distribution:

```julia
wd_obs = weight(base)  # weight supplied with the observation
logpdf(wd_obs, (value = 3.5, weight = 25))
```

```ansi
-51.098463330116815
```

```julia
wds = weight(base, [3, 1, 4])
logpdf(wds, [1.9, 2.1, 2.3])
```

```ansi
-7.551508265637382
```

Everything other than `logpdf` (sampling, `cdf`, quantiles, summary statistics) delegates to the underlying distribution, so a weighted distribution stays a complete generative object in a probabilistic programming model.

## Forward-series transforms

[`thin`](/lib/public#ModifiedDistributions.thin) and [`cumulative`](/lib/public#ModifiedDistributions.cumulative) attach a deterministic operation intended for a downstream count series (for example, one produced by a convolution layer): thinning by an ascertainment probability, or accumulating to cumulative incidence. `cumulative` is transparent to every distribution method. `thin` makes the law defective: it holds mass `p`, its `pdf` and `cdf` are `p` times the base's, and its `logpdf` gains `log(p)`:

```julia
td = thin(Gamma(2.0, 1.0), 0.3)
(thinned = logpdf(td, 2.0), base_plus_log_p = logpdf(Gamma(2.0, 1.0), 2.0) + log(0.3),
    mass = occurrence_probability(td))
```

```ansi
(thinned = -2.5108256237659905, base_plus_log_p = -2.5108256237659905, mass = 0.3)
```

A draw from a thinned law is `missing` with probability `1 - p`. A probability that depends on the event time, such as test sensitivity over an infection, takes a function of `t`; the mass and `cdf` are then numeric integrals (this needs QuadGK.jl loaded):

```julia
using QuadGK
tt = thin(LogNormal(1.5, 0.5), t -> 0.9 * exp(-0.1 * t))
(mass = occurrence_probability(tt), cdf_at_3 = cdf(tt, 3.0))
```

```ansi
(mass = 0.5591559199076725, cdf_at_3 = 0.15082651934416033)
```

Use [`weight`](/lib/public#ModifiedDistributions.weight) to score a record with a weight and leave the law unchanged.

The generic [`series_transform`](/lib/public#ModifiedDistributions.series_transform) accepts any callable `series -> series` as an escape hatch. `thin` and `cumulative` cover the common cases; `series_transform` takes any callable `series -> series`.

## Hazard modification

[`modify`](/lib/public#ModifiedDistributions.modify) changes a continuous distribution's hazard function through a link. Under proportional hazards the survival function is raised to the power `exp(effect)`, and the two values printed below agree:

```julia
base = Weibull(1.5, 2.0)
md = modify(base, 0.5)  # proportional hazards: h*(t) = exp(0.5) * h(t)
(modified = ccdf(md, 1.0), base_power = ccdf(base, 1.0)^exp(0.5))
```

```ansi
(modified = 0.5582708749558248, base_power = 0.558270874955825)
```

The default `log` link gives proportional hazards; `link = identity` gives additive hazards for non-negative effects.

## Exponential tilting

[`tilt`](/lib/public#ModifiedDistributions.tilt) weights a continuous density by `exp(rate * t)` and renormalises. Forward and backward generation times during growth at rate `r` are the tilts by `+r` and `-r`. A `Gamma`, `Exponential` or `Normal` stays in its own family:

```julia
d = tilt(Gamma(2.5, 2.0), -0.15)
(shape = shape(d), scale = scale(d))
```

```ansi
(shape = 2.5, scale = 1.5384615384615383)
```

Any other continuous base is normalised numerically, so its `cdf` and `quantile` are integrals (this needs QuadGK.jl loaded):

```julia
using QuadGK
tl = tilt(LogNormal(1.0, 0.5), -0.15)
(median = quantile(tl, 0.5), cdf_at_median = cdf(tl, quantile(tl, 0.5)))
```

```ansi
(median = 2.4607077293221495, cdf_at_median = 0.5000000000000001)
```

A rate at which the moment generating function is not finite throws a `DomainError`.

## Unwrapping

Modifiers nest, and [`get_dist`](/lib/public#ConvolvedDistributions.get_dist-Tuple{ModifiedDistributions.Affine}) / `get_dist_recursive` (from ConvolvedDistributions) peel them back off:

```julia
nested = weight(affine(Normal(0, 1); scale = 2.0), 3.0)
(get_dist(nested), get_dist_recursive(nested))
```

```ansi
(Affine(Normal(0.0, 1.0)), Normal(0.0, 1.0))
```

Downstream packages can extend `get_dist` for their own wrappers to join the same protocol.

## Extensions

Loading [ComposedDistributions.jl](https://github.com/EpiAware/ComposedDistributions.jl) alongside this package activates an extension that lets the modifier verbs apply to a composed `Sequential` chain, modifying the one scalar quantity the chain observes (see the [Modifiers across composed chains](/tutorials/composed-chains#composed-chains) tutorial for why there is exactly one observed scalar):

```julia
using ModifiedDistributions, ComposedDistributions, Distributions

chain = sequential(:onset_admit => Gamma(2.0, 1.0),
    :admit_death => LogNormal(0.5, 0.4))
wd = weight(chain, 3.0)  # weights the chain's observed total
logpdf(wd, 5.0)          # 3 times the log-density of the observed total
```

The extension in this package handles applying modifiers to a chain; the reverse direction — rewrapping modifier leaves inside a chain — lives in ComposedDistributions.jl. See the [Modifiers across composed chains](/tutorials/composed-chains#composed-chains) tutorial for a worked example.

Loading [ConvolvedDistributions.jl](https://github.com/EpiAware/ConvolvedDistributions.jl) activates a second extension that lets modified distributions serve as components of a distribution-level convolution, including under automatic differentiation:

```julia
using ModifiedDistributions, ConvolvedDistributions, Distributions

onset = modify(Gamma(2.0, 1.0), -log(2.0))
total = convolved(onset, LogNormal(0.5, 0.4))
cdf(total, 5.0)
```

For count-series convolutions with ascertainment (`gain = p` on `Convolution` or `Recurrence`) or cumulative counts (`cumsum(Convolution(...)(x))`), use [ComposableRecurrences.jl](https://github.com/EpiAware/ComposableRecurrences.jl) alongside [CensoredDistributions.jl](https://github.com/EpiAware/CensoredDistributions.jl). See the [Convolving modified distributions](/tutorials/convolved-modifiers#convolved-modifiers) tutorial for a worked example.

## Learning more
- Want the full interface? See the [Public API](/lib/public#public-api).

- Common questions are answered in the [FAQ](/how-to/faq#faq).

- Writing your own wrapper? See [Writing a new modifier](/developer/extending#extending).

- Want the packages ModifiedDistributions works alongside? See [Related packages](../index.md) on the home page.

## Getting help

For usage questions, ask on the [Julia Discourse](https://discourse.julialang.org) (the SciML or usage categories) or the [epinowcast community forum](https://community.epinowcast.org), our home for epidemiological modelling questions. Please use [GitHub issues](https://github.com/EpiAware/ModifiedDistributions.jl/issues) for bug reports and feature requests only.
