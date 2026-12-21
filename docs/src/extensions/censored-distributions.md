# [CensoredDistributions extension](@id extension-censored-distributions)

`ModifiedDistributionsCensoredDistributionsExt` is loaded automatically when CensoredDistributions is available alongside ModifiedDistributions.

## Scope

Load CensoredDistributions to censor modified distributions.
Censoring a likelihood-weighted law moves the weight outside the censored law, so the weight still scales the record.
This holds for `primary_censored`, `interval_censored` and `double_interval_censored`.
A regularly interval-censored law also sets the lattice that a discrete `modify` steps over.

```julia
using ModifiedDistributions, Distributions, CensoredDistributions

d = ModifiedDistributions.weight(Gamma(2.0, 1.0), 2.0)
primary_censored(d, Uniform(0.0, 1.0))  # a weighted primary-censored Gamma
```

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(ModifiedDistributions, :ModifiedDistributionsCensoredDistributionsExt)]
```
