Releases are documented using Github releases.

## 0.2.0 (unreleased)

### Breaking changes

- The `convolve_series` forwarding methods have been removed from the ConvolvedDistributions extension, with no deprecation.
  Count-series convolution with ascertainment (`gain = p`) or cumulative counts (`cumsum(Convolution(...)(x))`) now lives in ComposableRecurrences.jl.
  Modified distributions still serve as convolution components in ConvolvedDistributions.jl.
- `Weighted`, `weight` and `get_weight` are removed, with no shim.
  CensoredDistributions.jl is the single owner of likelihood weighting; a weight does not change a law's masses, so nothing else here depended on it.
- `get_dist`, `get_dist_recursive` and `occurrence_probability` are now the generic functions owned by EpiAwareADTools (at least 0.2.6), and this package adds methods for its wrappers and re-exports the names.
  The `get_dist(::Product)` method is dropped, since extending a foreign function on a foreign type is type piracy, and so is the extension's `get_dist(::Shared)`, which ComposedDistributions now owns.
- `total_mass` is renamed `occurrence_probability`, matching ComposedDistributions, with no alias.
- Sampling a defective `Modified` law with `rand` returns `missing` for non-occurrence instead of throwing.
  A batch draw is then a `Vector{Union{Missing, Float64}}`.
- The minimum supported Julia version is now 1.12.
- Compatibility: ComposedDistributions `0.2`, ConvolvedDistributions `0.4.2, 0.5`, EpiAwareADTools `0.2.6`.
  The `register_leaf_wrapper!` registration is removed, as ComposedDistributions 0.2 resolves leaf names at runtime (closes #137 and #143).

### Fixes

- The cdf family of `affine` and `thin` routes through the AD-safe hooks, so `cdf` gradients work as a leaf, inside a composed chain and inside a convolved sum.
- Duck-typed leaves (no `Distribution` supertype) work in the hazard and quadrature paths.
- `invlogccdf` is implemented for `Modified` (closed form for the log link, bracketing and bisection otherwise, a support scan for discrete bases), `Affine`, `Weighted` and `Transformed`.
- `rand` on the log-link and defective-capable paths now uses hazard inversion (`invlogccdf(d, -randexp(rng))`), so the same seed gives different draws than before.
- A `SurvivalDistributions` extension adds `hazard`, `loghazard` and `cumhazard` for the modifier wrappers without the `pdf / ccdf` cancellation.
- Inverting a proper law much wider than its base no longer throws: the upper-bracket cap is removed.
- A ComposableRecurrences extension supplies `delay_masses` for `affine`, `weight`, `modify` and `thin` leaves, so a modified leaf can sit in a `Convolution` or a compiled composed tree.
  A `thin` scales the masses by its factor, including through nested wrappers, and `cumulative` or any other op with no mass meaning throws.
