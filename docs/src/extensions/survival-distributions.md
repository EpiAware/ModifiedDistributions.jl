# [SurvivalDistributions extension](@id extension-survival-distributions)

`ModifiedDistributionsSurvivalDistributionsExt` is loaded automatically when SurvivalDistributions is available alongside ModifiedDistributions.

## Scope

Load SurvivalDistributions to get `hazard`, `loghazard` and `cumhazard` for modified distributions.
The cumulative hazard is read from `-logccdf`.
For a modification under the log or identity link the hazard comes from its closed form, not from `pdf / ccdf`.

```julia
using ModifiedDistributions, Distributions
using SurvivalDistributions: hazard, cumhazard

d = modify(Weibull(1.5, 2.0), 0.3)
hazard(d, 1.0), cumhazard(d, 1.0)
```

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(ModifiedDistributions, :ModifiedDistributionsSurvivalDistributionsExt)]
```
