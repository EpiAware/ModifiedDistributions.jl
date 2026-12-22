# [Mooncake extension](@id extension-mooncake)

`ModifiedDistributionsMooncakeExt` is loaded automatically when Mooncake is available alongside ModifiedDistributions.

## Scope

Load Mooncake to differentiate modified distributions with it, in forward or reverse mode.
Gradients through `logpdf`, `cdf` and `quantile` of a modified law work with `AutoMooncake`.

## Public API

```@autodocs
Modules = [Base.get_extension(ModifiedDistributions, :ModifiedDistributionsMooncakeExt)]
```
