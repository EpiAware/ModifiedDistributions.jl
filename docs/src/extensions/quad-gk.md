# [QuadGK extension](@id extension-quad-gk)

`ModifiedDistributionsQuadGKExt` is loaded automatically when QuadGK is available alongside ModifiedDistributions.

## Scope

Load QuadGK to evaluate a hazard modification that has no closed form.
This covers an effect that is a function of time, and a scalar effect under a link other than log or identity.
The extension integrates the modified hazard to get the survival function and density.
It also integrates the weighted densities behind `Tilted` laws without a closed-form moment generating function and behind time-varying thinning.

```julia
using ModifiedDistributions, Distributions, QuadGK

d = modify(Gamma(2.0, 1.0), t -> 0.1 * t)
logccdf(d, 3.0)
```

## Public API

The extension's docstrings render here.

```@autodocs
Modules = [Base.get_extension(ModifiedDistributions, :ModifiedDistributionsQuadGKExt)]
```
