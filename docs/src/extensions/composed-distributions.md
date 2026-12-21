# [ComposedDistributions extension](@id extension-composed-distributions)

`ModifiedDistributionsComposedDistributionsExt` is loaded automatically when ComposedDistributions is available alongside ModifiedDistributions.

## Scope

Load ComposedDistributions to use modifiers with composed trees in both directions.
A modifier applied to a `Sequential` chain wraps the chain's observed total.
A modifier applied to a `Parallel` wraps each branch and keeps the branch names.
A modified leaf inside a tree is a leaf wrapper, so the tree reads and rebuilds the law it wraps.
The thinning probability of `thin` is a free parameter, so it appears as a `:thin` row in `composed_to_table`.
The extension also gives `effective_intensity` for trees that contain `thin` nodes.

```julia
using ModifiedDistributions, Distributions, ComposedDistributions

chain = sequential(
    :onset_admit => Gamma(2.0, 1.0), :admit_death => LogNormal(0.5, 0.4)
)
affine(chain; scale = 2.0)  # an affine map of the onset-to-death total
```

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(ModifiedDistributions, :ModifiedDistributionsComposedDistributionsExt)]
```
