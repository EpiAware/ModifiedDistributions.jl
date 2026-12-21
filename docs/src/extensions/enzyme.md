# [Enzyme extension](@id extension-enzyme)

`ModifiedDistributionsEnzymeExt` is loaded automatically when Enzyme is available alongside ModifiedDistributions.

## Scope

Load Enzyme to differentiate modified distributions with it.
The extension marks two internal steps as inactive, so Enzyme does not differentiate through them.
The first plans the quadrature mesh for a numeric hazard modification, and the sum over that mesh is still differentiated.
The second brackets a quantile, and the derivative comes from the Newton step that follows it.
There is nothing to call: gradients through `logpdf`, `cdf` and `quantile` of a modified law work with `AutoEnzyme`.

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(ModifiedDistributions, :ModifiedDistributionsEnzymeExt)]
```
