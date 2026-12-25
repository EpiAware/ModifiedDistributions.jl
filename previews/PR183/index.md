# ModifiedDistributions

Change one thing about a delay distribution and keep using it as a distribution.

## Why ModifiedDistributions?
- Shift or rescale a delay, for example to add a reporting lag.

- Change its hazard, for example when an intervention halves the risk of admission.

- Weight it by the number of people who share a value, or keep only the share of events that are seen.

- Stack several changes on one delay, and get the original delay back.

## Getting started

See [documentation](https://modifieddistributions.epiaware.org/dev/) for a step-by-step guide.

Modifiers nest, so a real pipeline stacks several changes on one delay: an intervention that halves the hazard of admission, a half-day reporting lag, and a 60% ascertainment fraction.

```julia
using ModifiedDistributions, Distributions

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

Each stage compounds the three-day survival: halving the hazard raises it to its square root, and the reporting lag raises it further (day 3 is now effectively day 2.5 post-admission). The `thin` modifier then makes the law defective: only 60% of events occur, so the survival never falls below 0.4.

```julia
(baseline_survival = ccdf(admission, 3.0),
    after_intervention = ccdf(modify(admission, -log(2.0)), 3.0),
    after_reporting_lag = ccdf(lagged, 3.0),
    after_thinning = ccdf(pipeline, 3.0))
```

```ansi
(baseline_survival = 0.19914827347145578, after_intervention = 0.44626032029685964, after_reporting_lag = 0.536001394759049, after_thinning = 0.7216008368554294)
```

`get_dist` takes off the outer layer, which leaves the delay before thinning.

```julia
get_dist(pipeline)
```

```ansi
Affine distribution
Parameters:
  dist  = Modified(Gamma(2.0, 1.0), -0.6931471805599453; link=LogLink)
  scale = 1.0
  shift = 0.5
```

The [tutorials overview](/tutorials/index#getting-started) carries this same pipeline further: how modifiers work inside convolved delays and how modifiers apply across a composed chain.

## Relationship to Distributions.jl

Distributions.jl already supports affine arithmetic on some distributions (`2.0 * X + 1.0`) by returning a new parameterisation where one exists. `affine` instead wraps any univariate distribution with the exact change-of-variables maths, so it works uniformly and keeps the inner distribution recoverable via `get_dist`. Likewise `weight` replaces ad hoc `n * logpdf(d, x)` terms in model code with a distribution object that carries its weight, and `modify` gives hazard-scale transforms that have no Distributions.jl counterpart.

## Related packages
- [ComposedDistributions.jl](https://composeddistributions.epiaware.org/dev/): when you want to join the delays between events, such as symptom onset, admission and death, into one model.

- [ConvolvedDistributions.jl](https://convolveddistributions.epiaware.org/stable/): when you want the total of several delays, or the difference between two, without the steps in between.

- [CensoredDistributions.jl](https://censoreddistributions.epiaware.org/stable/): when event times are only known to the day or to a range.

- [LoweredDistributions.jl](https://lowereddistributions.epiaware.org/stable/): when you want to turn a delay into compartments for an ODE model.

- [ComposableRecurrences.jl](https://composablerecurrences.epiaware.org/dev/): when you want to turn infections over time into expected admissions or deaths over time.

- [DistributionsInference.jl](https://distributionsinference.epiaware.org/stable/): when you want to estimate the parameters of a model from data.

## Where to learn more
- Want to get started running code? See the [tutorials](/tutorials/index#getting-started).

- Want to understand the API? See the [API reference](https://modifieddistributions.epiaware.org/dev/lib/public).

- Want to see the code? Check out our [GitHub repository](https://github.com/EpiAware/ModifiedDistributions.jl).

## Getting help

For usage questions, ask on the [Julia Discourse](https://discourse.julialang.org) (the SciML or usage categories) or the [epinowcast community forum](https://community.epinowcast.org), our home for epidemiological modelling questions. Please use [GitHub issues](https://github.com/EpiAware/ModifiedDistributions.jl/issues) for bug reports and feature requests only.

## Contributing

We welcome contributions and new contributors! Please open an issue or pull request on [GitHub](https://github.com/EpiAware/ModifiedDistributions.jl). This package follows [ColPrac](https://github.com/SciML/ColPrac) and is formatted with [Runic](https://github.com/fredrikekre/Runic.jl).

## How to cite

If you use ModifiedDistributions in your work, please cite it. Citation metadata lives in `CITATION.cff` in the repository root, which GitHub renders as a "Cite this repository" button on the [repository page](https://github.com/EpiAware/ModifiedDistributions.jl).

## Code of conduct

Please note that the ModifiedDistributions project is released with a [Contributor Code of Conduct](https://github.com/EpiAware/.github/blob/main/CODE_OF_CONDUCT.md). By contributing, you agree to abide by its terms.
