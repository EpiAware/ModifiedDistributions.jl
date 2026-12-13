Releases are documented using Github releases.

## 0.2.0 (unreleased)

### Breaking changes

- The `convolve_series` forwarding methods have been removed from the ConvolvedDistributions extension, with no deprecation.
  Count-series convolution with ascertainment (`gain = p`) or cumulative counts (`cumsum(Convolution(...)(x))`) now lives in ComposableRecurrences.jl.
  Modified distributions still serve as convolution components in ConvolvedDistributions.jl.
- `occurrence_probability` is renamed `occurrence_probability`, matching ComposedDistributions, with no alias.
- Sampling a defective `Modified` law with `rand` returns `missing` for non-occurrence instead of throwing.
  A batch draw is then a `Vector{Union{Missing, Float64}}`.
- The minimum supported Julia version is now 1.12.
- Compatibility: ComposedDistributions `0.2`, ConvolvedDistributions `0.4.2, 0.5`, EpiAwareADTools `0.2.4`.
  The `register_leaf_wrapper!` registration is removed, as ComposedDistributions 0.2 resolves leaf names at runtime (closes #137 and #143).

### Fixes

- The cdf family of `affine`, `weight` and `thin` routes through the AD-safe hooks, so `cdf` gradients work as a leaf, inside a composed chain and inside a convolved sum.
- Duck-typed leaves (no `Distribution` supertype) work in the hazard and quadrature paths.
