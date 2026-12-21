# [Mooncake extension](@id extension-mooncake)

`ModifiedDistributionsMooncakeExt` is loaded automatically when Mooncake is available alongside ModifiedDistributions.

## Scope

Load Mooncake to differentiate modified distributions with it, in forward or reverse mode.
The extension marks two internal steps as having zero derivative, so Mooncake does not differentiate through them.
The first plans the quadrature mesh for a numeric hazard modification, and the sum over that mesh is still differentiated.
The second brackets a quantile, and the derivative comes from the Newton step that follows it.
There is nothing to call: gradients through `logpdf`, `cdf` and `quantile` of a modified law work with `AutoMooncake`.

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(ModifiedDistributions, :ModifiedDistributionsMooncakeExt)]
```
