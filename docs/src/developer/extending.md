# [Writing a new modifier](@id extending)

A modifier is a wrapper type around exactly one univariate distribution that changes one behaviour and delegates the rest.
This page describes the pattern the built-in modifiers follow, using them as worked examples.

## The shape of a modifier

1. **A wrapper struct** subtyping `UnivariateDistribution`, holding the inner distribution plus the modifier's parameters.
   Validate parameters in an inner constructor — see `Affine`'s positive-scale check in [`src/Affine.jl`](https://github.com/EpiAware/ModifiedDistributions.jl/blob/main/src/Affine.jl).
2. **A lowercase constructor verb** (`affine`, `weight`, `thin`, `modify`) as the user-facing entry point.
   Keep one spelling per operation: no aliases, and no `::Nothing` passthrough that returns the distribution unchanged.
   Callers that have nothing to apply do not call the verb.
3. **A `get_dist` method** exposing the inner distribution, one line:

   ```julia
   import ModifiedDistributions: get_dist  # the EpiAwareADTools generic, re-exported here
   get_dist(d::MyWrapper) = d.dist
   ```

   Import the function before adding the method; a bare definition in your own module would create a new function instead.
   This joins your wrapper to the unwrap protocol, so `get_dist_recursive` and downstream tooling work without knowing your type.

## Delegation

Most methods should delegate to the inner distribution.
For bulk delegation, `Transformed` uses an `@eval` loop worth copying:

```julia
for f in (:minimum, :maximum, :mean, :var, :std, :mode, :median,
    :skewness, :kurtosis, :entropy)
    @eval Distributions.$f(d::MyWrapper) = Distributions.$f(d.dist)
end
```

Then override only the methods your modifier actually changes (`logpdf` for a weight, the full change-of-variables set for an affine map).
Remember `Base.eltype` — without it, batch sampling `rand(rng, d, n)` falls back to `Vector{Any}` and errors.

## Forward-transform ops

A new forward op does not need a new wrapper type.
Pass any callable `series -> series` to `series_transform(d, f)`.
`thin` and `cumulative` carry typed ops of their own, which stay private; read a thin factor through `thin_factors` or `get_factor`.

## AD friendliness

Keep branches data-driven (on types and object identity), never on sampled parameter values, so gradients survive all backends.
Add a gradient scenario for your modifier to `test/ADFixtures/src/ADFixtures.jl`, mirroring the existing entries — the AD CI sweeps it across ForwardDiff, ReverseDiff, Enzyme and Mooncake automatically.

## Checklist

- [ ] Struct + validated inner constructor
- [ ] Constructor verb
- [ ] `get_dist` method
- [ ] Delegations + overridden behaviour
- [ ] `Base.eltype`
- [ ] Docstrings in the house style (`@doc` blocks, `# Examples`, `# See also`)
- [ ] Export the verb; mark the type `public` in `src/public.jl`
- [ ] Tests in `test/MyWrapper.jl` + an ADFixtures scenario
