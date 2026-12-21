# Frequently asked questions

## How do I create a modified distribution?

Each modifier is a plain function taking a distribution and returning a distribution. The printed result below shows each wrapper displaying the distribution it wraps:

```julia
using ModifiedDistributions, Distributions

[affine(LogNormal(1.5, 0.5); scale = 2.0, shift = 1.0),
    weight(Normal(2.0, 1.0), 10.0),
    thin(Gamma(2.0, 1.0), 0.3),
    cumulative(Gamma(2.0, 1.0)),
    modify(Weibull(1.5, 2.0), 0.5)]
```

```ansi
5-element Vector{ModifiedDistributions.AbstractModifiedDistribution{Distributions.Univariate, Distributions.Continuous}}:
 Affine(LogNormal(1.5, 0.5))
 Weighted(Normal(2.0, 1.0))
 Transformed(Gamma(2.0, 1.0))
 Transformed(Gamma(2.0, 1.0))
 Modified(Weibull(1.5, 2.0), 0.5; link=LogLink)
```

These verbs are the documented constructors. The wrapper types (`Affine`, `Weighted`, `Transformed`, `Modified`) are public so you can dispatch on them and read their payloads with the `get_*` accessors, but build them with the verbs, which do the argument checking.

## What are the three weight scenarios for `weight`?
1. A fixed constructor weight: `weight(d, 10.0)` multiplies `logpdf` by 10.

2. An observation-time weight: `weight(d)` stores `missing` and expects joint observations `(value = x, weight = w)`.

3. Vectorised weights: `weight(d, [3, 1, 4])` builds a `Product` of weighted components for vector observations. For a different distribution per observation, build the product yourself: `product_distribution(weight.(dists, [3, 1, 4]))`.

Constructor and observation weights combine by multiplication when both are present.

In every form the result stays a real, samplable Distributions.jl distribution. See the [Weighted likelihoods](/tutorials/weighted-likelihoods#weighted-likelihoods) tutorial's _Weighted distributions stay samplable_ section for why that matters in a PPL.

## Why does a zero or missing weight give `-Inf` rather than `NaN`?

`0 * logpdf` would be `NaN` at an out-of-support value (`logpdf = -Inf`), which poisons a sampler. `weight` short-circuits a zero or missing weight straight to `-Inf` instead. See the [Weighted likelihoods](/tutorials/weighted-likelihoods#weighted-likelihoods) tutorial's _Why zero and missing weights give `-Inf`_ section for the full reasoning, including why it keeps automatic differentiation well defined.

## Why does `thin` change `logpdf`?

`thin(d, p)` makes the law defective: it holds mass `p`, its `pdf` and `cdf` are `p` times those of `d`, and its `logpdf` gains `log(p)`. A draw is `missing` with probability `1 - p`. The same factor scales a downstream count series, which is how a convolution layer uses it. If you want to score a record with a weight and leave the law unchanged, use `weight` instead. Read the factor with `thin_factors(d)`, or `get_factor(d)` for the outermost layer. `cumulative` is transparent to every distribution method.

## What is the difference between `get_dist` and `get_dist_recursive`?

`get_dist` removes one layer of wrapping. `get_dist_recursive` keeps unwrapping until it reaches a distribution with no more layers. See the [Unwrapping](/tutorials/index#getting-started) section of the Getting started overview for a worked example.

## Can I combine modifiers in any order?

Yes. Each modifier is a thin wrapper around whatever you pass it, so `weight(affine(d; scale = 2), 10)` and `affine(weight(d, 10); scale = 2)` both work. Order matters for meaning, not validity: modify the distribution first, then weight the resulting likelihood term, unless you have a reason to do otherwise.

## Which hazard modifications does `modify` support?

The `effect` is a scalar, a callable `effect(t)`, or a per-bin vector, and the path is chosen by the base and the link (see the [Getting started](/tutorials/index#getting-started) overview and the [modifier pipeline](/tutorials/modifier-pipeline#modifier-pipeline) tutorial for the closed-form maths).

|       Base |               Effect |                                              Link |                                                                                                                                                                                                                                                                                                  Behaviour |
| ----------:| --------------------:| -------------------------------------------------:| ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------:|
| Continuous |               Scalar |                                             `log` |                                                                                                                                                                                                                                       Closed form: proportional hazards, survival raised to `exp(effect)`. |
| Continuous |     Scalar, negative |                                        `identity` | Closed form: hazard clamped to `max(h(t) + β, 0)`, survival reconstructed exactly from the base cumulative hazard between clamp knots (no quadrature). A non-monotone base hazard can go sub-stochastic (defective) under a strong negative effect, and `quantile`/`rand` above the total mass then throw. |
|   Discrete |       Per-bin vector | any (including `logit` or a custom `hazard_link`) |                                                                                                                                                 Closed form: reshapes each delay bin's reporting hazard on the link scale, reconstructing the PMF exactly — the epinowcast discrete-time reporting hazard. |
| Continuous | Callable `effect(t)` |                                               any |                                                    Numeric: a time-varying hazard has no closed-form cumulative hazard, so it is integrated numerically, which needs a quadrature backend loaded (`using QuadGK`); without one, evaluating such a `Modified` throws an `ArgumentError` naming the backend. |

The epinowcast reference-by-report expected-count matrix layer stays upstream in [CensoredDistributions.jl](https://github.com/EpiAware/CensoredDistributions.jl).

## Which parts of a modified distribution can I fit?

Inside a composed tree, a modifier's own parameters are parameters of the leaf. `uncertain` takes a prior on each, and `update`, `composed_to_table` and the fitting codec carry them with the delay's own. An `affine` layer gives `scale` and `shift`, `thin` gives `thin`, `tilt` gives `rate`, and a scalar `modify` effect gives `effect`. A per-bin effect gives `effect_1`, `effect_2` and so on, and a piecewise effect gives `breaks_1`, … and each non-zero `multiplier_i`. A thin by breaks and probabilities, `thin(d, breaks, probabilities)`, gives `thin_breaks_i` and `thin_prob_i`. A name used by several layers is numbered from the outermost, so two thins are `thin_1` and `thin_2`.

```julia
uncertain(thin(Gamma(2.0, 1.0), 0.6); thin = Beta(2.0, 3.0))
```

Keep the multipliers positive and the breaks strictly increasing; the constructor rejects anything else. The zero multipliers of a `gate` are structure, so a gate's parameters are its window and its open multiplier. A weight is data and a function effect or thin probability carries no parameters, so a fit cannot see inside it. Use a piecewise or scalar effect for a quantity you want to fit.

Outside a composed tree, `params(d)` lists the base parameters followed by a scalar effect or the vector of per-bin effects. `get_breaks`, `get_multipliers` and `with_effect` read and rebuild a piecewise effect. `shift_effect(effect, s)` moves a calendar-time piecewise effect to time since an origin at `s`. Breakpoints at or before `s` are dropped, so the shifted effect starts from the multiplier in force at `s`.

## How do I condition a law on an event?

`conditioned_on(d, pred; prob)` is the law of a draw of `d` given that `pred` holds of it. Sampling with `rand` draws from `d` until `pred` is true, and gives up with an error after `max_tries` draws. The predicate `pred` receives exactly what `rand(d)` returns, so a composed law takes a function of its record of draws.

The density needs the probability of the event. Give `prob` as a number, or as a function of the base law so that it moves with fitted parameters, for example `prob = b -> ccdf(b, 1.0)`. Without `prob`, `logpdf` refuses rather than guess, and `cdf` and `quantile` are not available.

## Does this work with composed distribution chains?

Yes. Loading [ComposedDistributions.jl](https://github.com/EpiAware/ComposedDistributions.jl) activates a package extension that lets the modifier verbs apply to a `Sequential` chain's one observed scalar (a `Parallel` has no single observed scalar, so the verbs are not defined for it). See the [Modifiers across composed chains](/tutorials/composed-chains#composed-chains) tutorial for why a chain has exactly one observed scalar and a worked example.

## How do I cite ModifiedDistributions?

See the citation section of the [README](https://github.com/EpiAware/ModifiedDistributions.jl#supporting-and-citing).
