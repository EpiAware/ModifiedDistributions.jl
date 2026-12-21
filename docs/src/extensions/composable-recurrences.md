# [ComposableRecurrences extension](@id extension-composable-recurrences)

`ModifiedDistributionsComposableRecurrencesExt` is loaded automatically when ComposableRecurrences is available alongside ModifiedDistributions.

## Scope

Load ComposableRecurrences to turn modified delays into masses on whole lags with `delay_masses`.
A `thin(d, p)` delay gives the masses of `d` scaled by `p`.
`affine`, `modify` and `weight` use the generic path, and a `weight` does not change the masses.
Other forward operations, such as `cumulative`, have no meaning as masses and throw an error.

```julia
using ModifiedDistributions, Distributions
using ComposableRecurrences: delay_masses

sum(delay_masses(thin(Gamma(2.0, 1.0), 0.5), 20))  # about 0.5
```

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(ModifiedDistributions, :ModifiedDistributionsComposableRecurrencesExt)]
```
