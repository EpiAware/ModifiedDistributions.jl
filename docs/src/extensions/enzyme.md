# [Enzyme extension](@id extension-enzyme)

`ModifiedDistributionsEnzymeExt` is loaded automatically when Enzyme is available alongside ModifiedDistributions.

## Scope

Load Enzyme to differentiate modified distributions with it.
Gradients through `logpdf`, `cdf` and `quantile` of a modified law work with `AutoEnzyme`.

## Public API

```@autodocs
Modules = [Base.get_extension(ModifiedDistributions, :ModifiedDistributionsEnzymeExt)]
```
