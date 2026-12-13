Releases are documented using Github releases.

## 0.2.0 (unreleased)

### Breaking changes

- The `convolve_series` forwarding methods have been removed from the ConvolvedDistributions extension, with no deprecation.
  Count-series convolution with ascertainment (`gain = p`) or cumulative counts (`cumsum(Convolution(...)(x))`) now lives in ComposableRecurrences.jl.
  Modified distributions still serve as convolution components in ConvolvedDistributions.jl.
- Version bumped from 0.1.0 to 0.2.0 to reflect this removal.
- The minimum supported Julia version is now 1.12.
