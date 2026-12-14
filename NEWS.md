Releases are documented using Github releases.

## 0.2.0 (unreleased)

### Breaking changes

- `thin(d, p)` is now a defective law, with no deprecation.
  Before, it was transparent to every distribution method and only scaled a downstream count series.
  Now the event occurs with probability `p`: `occurrence_probability` is `p` times that of `d` (so `cdf(d, Inf) == p`), `pdf` and `cdf` are `p` times those of `d`, `logpdf` is `log(p) + logpdf(d)`, and `rand` returns `missing` with probability `1 - p` (a batch draw is a `Vector{Union{Missing, Float64}}`).
  `quantile` and `invlogccdf` above the mass `p` throw a `DomainError`.
  The factor still scales a downstream count series, and a ComposableRecurrences kernel from a thinned law now sums to `p` times that of the inner law.
  Use `weight(d, w)` to score a record with a weight and leave the law unchanged.
- `quantile` of a defective `Modified` law at a probability above its total mass now throws a `DomainError` (was an `ArgumentError`).
  This is the error type ConvolvedDistributions treats as an undefined quantile, so a defective modified law can be a component of a convolution or a competing-risks race.
- The `convolve_series` forwarding methods have been removed from the ConvolvedDistributions extension, with no deprecation.
  Count-series convolution with ascertainment (`gain = p`) or cumulative counts (`cumsum(Convolution(...)(x))`) now lives in ComposableRecurrences.jl.
  Modified distributions still serve as convolution components in ConvolvedDistributions.jl.
- ConvolvedDistributions (0.5) is now a dependency, and `get_dist`, `get_dist_recursive` and `occurrence_probability` are its generic functions: this package adds methods for its wrappers and re-exports the names.
  The `get_dist(::Product)` method is dropped (ConvolvedDistributions owns the Product unwrap), and so is the extension's `get_dist(::Shared)`, which ComposedDistributions owns.
  The ConvolvedDistributions extension is gone: its batched-evaluation traits live in the package itself.
- `total_mass` is renamed `occurrence_probability`, matching ComposedDistributions, with no alias.
- Sampling a defective `Modified` law with `rand` returns `missing` for non-occurrence instead of throwing.
  A batch draw is then a `Vector{Union{Missing, Float64}}`.
- The minimum supported Julia version is now 1.12.
- Compatibility: ComposedDistributions `0.2`, ConvolvedDistributions `0.5`, EpiAwareADTools `0.2.5`.
  The `register_leaf_wrapper!` registration is removed, as ComposedDistributions 0.2 resolves leaf names at runtime (closes #137 and #143).

### Fixes

- The cdf family of `affine`, `weight` and `thin` routes through the AD-safe hooks, so `cdf` gradients work as a leaf, inside a composed chain and inside a convolved sum.
- Duck-typed leaves (no `Distribution` supertype) work in the hazard and quadrature paths.
- `invlogccdf` is implemented for `Modified` (closed form for the log link, bracketing and bisection otherwise, a support scan for discrete bases), `Affine`, `Weighted` and `Transformed`.
- `rand` on the log-link and defective-capable paths now uses hazard inversion (`invlogccdf(d, -randexp(rng))`), so the same seed gives different draws than before.
- A `SurvivalDistributions` extension adds `hazard`, `loghazard` and `cumhazard` for the modifier wrappers without the `pdf / ccdf` cancellation.
- Inverting a proper law much wider than its base no longer throws: the upper-bracket cap is removed.
- A ComposableRecurrences extension supplies `delay_masses` for `affine`, `weight`, `modify` and `thin` leaves, so a modified leaf can sit in a `Convolution` or a compiled composed tree.
  A `thin` scales the masses by its factor, including through nested wrappers, and `cumulative` or any other op with no mass meaning throws.
