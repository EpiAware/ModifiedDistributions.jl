# ModifiedDistributions <picture><source media="(prefers-color-scheme: dark)" srcset="docs/src/assets/logo-dark.svg"><img src="docs/src/assets/logo.svg" width="150" alt="ModifiedDistributions logo" align="right"></picture>

<!-- badges:start -->
| **Documentation** | **Build Status** | **Code Quality** | **License & DOI** | **Downloads** |
|:-----------------:|:----------------:|:----------------:|:-----------------:|:-------------:|
| [![Stable](https://img.shields.io/badge/docs-stable-blue.svg)](https://modifieddistributions.epiaware.org/stable/) [![Dev](https://img.shields.io/badge/docs-dev-blue.svg)](https://modifieddistributions.epiaware.org/dev/) | [![Test](https://github.com/EpiAware/ModifiedDistributions.jl/actions/workflows/test.yaml/badge.svg?branch=main)](https://github.com/EpiAware/ModifiedDistributions.jl/actions/workflows/test.yaml) [![codecov](https://codecov.io/gh/EpiAware/ModifiedDistributions.jl/graph/badge.svg)](https://codecov.io/gh/EpiAware/ModifiedDistributions.jl) [![AD](https://github.com/EpiAware/ModifiedDistributions.jl/actions/workflows/ad.yaml/badge.svg?branch=main)](https://github.com/EpiAware/ModifiedDistributions.jl/actions/workflows/ad.yaml) | [![code style: runic](https://img.shields.io/badge/code_style-%E1%9A%B1%E1%9A%A2%E1%9A%BE%E1%9B%81%E1%9A%B2-black)](https://github.com/fredrikekre/Runic.jl) [![Aqua QA](https://raw.githubusercontent.com/JuliaTesting/Aqua.jl/master/badge.svg)](https://github.com/JuliaTesting/Aqua.jl) [![JET](https://img.shields.io/badge/%E2%9C%88%EF%B8%8F%20tested%20with%20-%20JET.jl%20-%20red)](https://github.com/aviatesk/JET.jl) | [![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT) | [![Downloads](https://img.shields.io/badge/dynamic/json?url=http%3A%2F%2Fjuliapkgstats.com%2Fapi%2Fv1%2Ftotal_downloads%2FModifiedDistributions&query=total_requests&label=Downloads)](https://juliapkgstats.com/pkg/ModifiedDistributions) [![Downloads](https://img.shields.io/badge/dynamic/json?url=http%3A%2F%2Fjuliapkgstats.com%2Fapi%2Fv1%2Fmonthly_downloads%2FModifiedDistributions&query=total_requests&suffix=%2Fmonth&label=Downloads)](https://juliapkgstats.com/pkg/ModifiedDistributions) |

| ForwardDiff | ReverseDiff (tape) | ReverseDiff (compiled) | Enzyme forward | Enzyme reverse | Mooncake reverse | Mooncake forward |
|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| [![cov ForwardDiff](https://codecov.io/gh/EpiAware/ModifiedDistributions.jl/graph/badge.svg?flag=ad-forwarddiff)](https://app.codecov.io/gh/EpiAware/ModifiedDistributions.jl?flags%5B0%5D=ad-forwarddiff) | [![cov ReverseDiff](https://codecov.io/gh/EpiAware/ModifiedDistributions.jl/graph/badge.svg?flag=ad-reversediff)](https://app.codecov.io/gh/EpiAware/ModifiedDistributions.jl?flags%5B0%5D=ad-reversediff) | [![cov ReverseDiff compiled](https://codecov.io/gh/EpiAware/ModifiedDistributions.jl/graph/badge.svg?flag=ad-reversediff-compiled)](https://app.codecov.io/gh/EpiAware/ModifiedDistributions.jl?flags%5B0%5D=ad-reversediff-compiled) | [![cov Enzyme forward](https://codecov.io/gh/EpiAware/ModifiedDistributions.jl/graph/badge.svg?flag=ad-enzyme-forward)](https://app.codecov.io/gh/EpiAware/ModifiedDistributions.jl?flags%5B0%5D=ad-enzyme-forward) | [![cov Enzyme reverse](https://codecov.io/gh/EpiAware/ModifiedDistributions.jl/graph/badge.svg?flag=ad-enzyme-reverse)](https://app.codecov.io/gh/EpiAware/ModifiedDistributions.jl?flags%5B0%5D=ad-enzyme-reverse) | [![cov Mooncake reverse](https://codecov.io/gh/EpiAware/ModifiedDistributions.jl/graph/badge.svg?flag=ad-mooncake-reverse)](https://app.codecov.io/gh/EpiAware/ModifiedDistributions.jl?flags%5B0%5D=ad-mooncake-reverse) | [![cov Mooncake forward](https://codecov.io/gh/EpiAware/ModifiedDistributions.jl/graph/badge.svg?flag=ad-mooncake-forward)](https://app.codecov.io/gh/EpiAware/ModifiedDistributions.jl?flags%5B0%5D=ad-mooncake-forward) |
<!-- badges:end -->

Wrappers for [Distributions.jl](https://github.com/JuliaStats/Distributions.jl) univariate distributions that each change one behaviour — rescaling, likelihood weighting, hazard modification, or a forward transform — while everything else keeps working, plus the generic `get_dist` unwrap protocol.

## Why ModifiedDistributions?

A delay distribution in an infectious disease model is rarely used exactly as fitted.
An intervention changes its hazard, a reporting lag shifts it in time, and the counts it is scored against arrive with weights or an ascertainment probability.
Each of these is a small change to one distribution, but deriving it by hand each time scatters change-of-variables maths and ad hoc `n * logpdf(...)` terms through model code.

ModifiedDistributions wraps each change as one small, composable piece that is still a complete distribution.

- Every wrapper stays a complete distribution (sampling, quantiles, moments), so a modified delay works anywhere the distribution it wraps does.
- Wrappers nest and unwrap cleanly, so a pipeline built from several small changes stays inspectable and reversible rather than collapsing into one opaque function.
- Weighting a likelihood is a one-line wrapper instead of an ad hoc `n * logpdf(...)` term.
- Hazard-scale changes, such as an intervention that shifts risk, have no Distributions.jl counterpart and are given here in closed form.
- Thinning makes a law defective, so an ascertainment probability is part of the distribution rather than a factor applied afterwards.
- The same wrappers apply across ComposedDistributions.jl chains and ConvolvedDistributions.jl distribution convolutions, so a delay modified once carries that change through the rest of the pipeline.

## Getting started

See [documentation](https://modifieddistributions.epiaware.org/dev/) for a step-by-step guide.

Modifiers nest, so a real pipeline stacks several changes on one delay: an intervention that halves the hazard of admission, a half-day reporting lag, and a 60% ascertainment fraction.

```julia
using ModifiedDistributions, Distributions

admission = Gamma(2.0, 1.0)   # baseline infection-to-admission delay

lagged = affine(modify(admission, -log(2.0)); shift = 0.5)
pipeline = thin(lagged, 0.6)
```

`pipeline` prints as the nested wrapper it is.

```julia
pipeline
```

Each stage compounds the three-day survival: halving the hazard raises it to its square root, and the reporting lag raises it further (day 3 is now effectively day 2.5 post-admission).
The `thin` modifier then makes the law defective: only 60% of events occur, so the survival never falls below 0.4.

```julia
(baseline_survival = ccdf(admission, 3.0),
    after_intervention = ccdf(modify(admission, -log(2.0)), 3.0),
    after_reporting_lag = ccdf(lagged, 3.0),
    after_thinning = ccdf(pipeline, 3.0))
```

Unwrapping recovers the baseline delay underneath every layer.

```julia
using ConvolvedDistributions: get_dist_recursive
get_dist_recursive(pipeline) == admission
```

The [tutorials overview](https://modifieddistributions.epiaware.org/dev/tutorials/) carries this same pipeline further: how modifiers work inside convolved delays and how modifiers apply across a composed chain.

## Relationship to Distributions.jl

Distributions.jl already supports affine arithmetic on some distributions (`2.0 * X + 1.0`) by returning a new parameterisation where one exists.
`affine` instead wraps any univariate distribution with the exact change-of-variables maths, so it works uniformly and keeps the inner distribution recoverable via `get_dist`.
Likewise `weight` replaces ad hoc `n * logpdf(d, x)` terms in model code with a distribution object that carries its weight, and `modify` gives hazard-scale transforms that have no Distributions.jl counterpart.

## Related packages

- [ComposedDistributions.jl](https://composeddistributions.epiaware.org/dev/) composes distributions into event-tree chains; a package extension here lets the modifier verbs apply across a chain's observed total, and hosts the leaf protocol that lets a modified leaf compose inside a chain.
- [ConvolvedDistributions.jl](https://convolveddistributions.epiaware.org/stable/) sums independent delays, and is a dependency of this package, so modified distributions serve as convolution components directly (for count-series convolutions with ascertainment `gain = p` or cumulative counts `cumsum(Convolution(...)(x))`, use [ComposableRecurrences.jl](https://github.com/EpiAware/ComposableRecurrences.jl)).
- [LoweredDistributions.jl](https://lowereddistributions.epiaware.org/dev/) turns a distribution into a backend-agnostic dynamical-systems representation.
  Its package extension lowers modifiers that carry dynamics (an `affine` rescale or a `modify` hazard change on an `Exponential`) and refuses observation-only ones (a shift, a `weight`, or a forward transform) rather than approximating them.
- [CensoredDistributions.jl](https://censoreddistributions.epiaware.org/stable/) builds primary-event and interval censoring on distributions, including ones already modified by this package.
- [DistributionsInference.jl](https://github.com/EpiAware/DistributionsInference.jl) fits these distributions to data.

## Where to learn more

- Want to get started running code?
  See the [tutorials](https://modifieddistributions.epiaware.org/dev/tutorials/).
- Want to understand the API?
  See the [API reference](https://modifieddistributions.epiaware.org/dev/lib/public).
- Want to see the code?
  Check out our [GitHub repository](https://github.com/EpiAware/ModifiedDistributions.jl).

## Getting help

For usage questions, ask on the [Julia Discourse](https://discourse.julialang.org) (the SciML or usage categories) or the [epinowcast community forum](https://community.epinowcast.org), our home for epidemiological modelling questions.
Please use [GitHub issues](https://github.com/EpiAware/ModifiedDistributions.jl/issues)
for bug reports and feature requests only.

<!-- standard-sections:start -->
<!-- MANAGED by EpiAwarePackageTools.scaffold — do not edit between the
     markers. These standard sections are re-rendered on every update;
     edit the package-owned sections outside them, or CITATION.cff. -->

## Contributing

We welcome contributions and new contributors!
Please open an issue or pull request on [GitHub](https://github.com/EpiAware/ModifiedDistributions.jl).
This package follows [ColPrac](https://github.com/SciML/ColPrac) and is formatted with [Runic](https://github.com/fredrikekre/Runic.jl).

## How to cite

If you use ModifiedDistributions in your work, please cite it.
Citation metadata lives in `CITATION.cff` in the repository root, which GitHub renders as a "Cite this repository" button on the [repository page](https://github.com/EpiAware/ModifiedDistributions.jl).

## Code of conduct

Please note that the ModifiedDistributions project is released with a [Contributor Code of Conduct](https://github.com/EpiAware/.github/blob/main/CODE_OF_CONDUCT.md).
By contributing, you agree to abide by its terms.
<!-- standard-sections:end -->
