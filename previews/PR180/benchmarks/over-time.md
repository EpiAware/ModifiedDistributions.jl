# Performance over time

How `ModifiedDistributions`'s benchmark suites have moved across recent revisions: an overall summary across the package first, then one section per suite.

## Summary

Each benchmark suite's headline timing across recent revisions.

_Not enough comparable revisions to compute ratios yet — the summary populates once a second revision is benchmarked._

_Tables below show the most recent 1 revision, columns labelled by commit date._

## AD gradients

### Time

| Benchmark                                                                        | 887b89c1cf5061...  |
|:-------------------------------------------------------------------------------- |:------------------:|
| Affine LogNormal scale+shift logpdf/Enzyme forward                               |   3.88 ± 0.12 μs   |
| Affine LogNormal scale+shift logpdf/Enzyme reverse                               |  0.249 ± 0.024 μs  |
| Affine LogNormal scale+shift logpdf/ForwardDiff                                  |  0.683 ± 0.051 μs  |
| Affine LogNormal scale+shift logpdf/Mooncake forward                             |   11.5 ± 0.65 μs   |
| Affine LogNormal scale+shift logpdf/Mooncake reverse                             |   12.8 ± 0.99 μs   |
| Affine LogNormal scale+shift logpdf/ReverseDiff (tape)                           |   13.2 ± 0.7 μs    |
| Modified LogNormal identity-link logpdf/Enzyme forward                           |  4.11 ± 0.074 μs   |
| Modified LogNormal identity-link logpdf/Enzyme reverse                           |   1.58 ± 0.47 μs   |
| Modified LogNormal identity-link logpdf/ForwardDiff                              |   0.861 ± 0.1 μs   |
| Modified LogNormal identity-link logpdf/Mooncake forward                         |    16 ± 0.75 μs    |
| Modified LogNormal identity-link logpdf/Mooncake reverse                         |   31.5 ± 3.9 μs    |
| Modified LogNormal identity-link logpdf/ReverseDiff (tape)                       |   26.1 ± 0.93 μs   |
| Modified LogNormal log-link logpdf/Enzyme forward                                |    4 ± 0.079 μs    |
| Modified LogNormal log-link logpdf/Enzyme reverse                                | 0.569 ± 0.0048 μs  |
| Modified LogNormal log-link logpdf/ForwardDiff                                   |  0.785 ± 0.028 μs  |
| Modified LogNormal log-link logpdf/Mooncake forward                              |   15.1 ± 0.63 μs   |
| Modified LogNormal log-link logpdf/Mooncake reverse                              |   29.8 ± 3.7 μs    |
| Modified LogNormal log-link logpdf/ReverseDiff (tape)                            |   21.5 ± 0.79 μs   |
| Modified discrete logit-link per-bin logpdf/Enzyme forward                       |   11.5 ± 2.9 μs    |
| Modified discrete logit-link per-bin logpdf/Enzyme reverse                       |   14.7 ± 3.4 μs    |
| Modified discrete logit-link per-bin logpdf/ForwardDiff                          |   3.44 ± 0.58 μs   |
| Modified discrete logit-link per-bin logpdf/Mooncake forward                     | 0.0504 ± 0.011 ms  |
| Modified discrete logit-link per-bin logpdf/Mooncake reverse                     |  0.0892 ± 0.01 ms  |
| Modified discrete logit-link per-bin logpdf/ReverseDiff (tape)                   | 0.0367 ± 0.0033 ms |
| Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme forward     | 0.132 ± 0.0012 ms  |
| Modified numeric quadrature clamped additive LogNormal logpdf/ForwardDiff        | 0.103 ± 0.00055 ms |
| Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake forward   |  0.586 ± 0.018 ms  |
| Modified numeric quadrature clamped additive LogNormal logpdf/ReverseDiff (tape) |  0.543 ± 0.086 ms  |
| Product{Weighted} LogNormal vector logpdf/Enzyme forward                         |   4.69 ± 0.35 μs   |
| Product{Weighted} LogNormal vector logpdf/Enzyme reverse                         |   1.05 ± 0.25 μs   |
| Product{Weighted} LogNormal vector logpdf/ForwardDiff                            |  0.799 ± 0.052 μs  |
| Product{Weighted} LogNormal vector logpdf/Mooncake forward                       |   12.9 ± 0.72 μs   |
| Product{Weighted} LogNormal vector logpdf/Mooncake reverse                       |    20 ± 1.4 μs     |
| Product{Weighted} LogNormal vector logpdf/ReverseDiff (tape)                     |   11.4 ± 0.66 μs   |
| Thinned convolved series sum/Enzyme forward                                      |   6.49 ± 0.15 μs   |
| Thinned convolved series sum/Enzyme reverse                                      |   2.89 ± 0.07 μs   |
| Thinned convolved series sum/ForwardDiff                                         |  2.75 ± 0.063 μs   |
| Thinned convolved series sum/Mooncake forward                                    |    16 ± 0.83 μs    |
| Thinned convolved series sum/Mooncake reverse                                    |    21.1 ± 2 μs     |
| Thinned convolved series sum/ReverseDiff (tape)                                  |    25 ± 0.83 μs    |
| Transformed cumulative LogNormal logpdf/Enzyme forward                           |   3.7 ± 0.061 μs   |
| Transformed cumulative LogNormal logpdf/Enzyme reverse                           |  0.189 ± 0.019 μs  |
| Transformed cumulative LogNormal logpdf/ForwardDiff                              |  0.474 ± 0.085 μs  |
| Transformed cumulative LogNormal logpdf/Mooncake forward                         |   7.87 ± 0.36 μs   |
| Transformed cumulative LogNormal logpdf/Mooncake reverse                         |   18.4 ± 4.2 μs    |
| Transformed cumulative LogNormal logpdf/ReverseDiff (tape)                       |   11.9 ± 0.59 μs   |
| Transformed series_transform LogNormal logpdf/Enzyme forward                     |  3.69 ± 0.068 μs   |
| Transformed series_transform LogNormal logpdf/Enzyme reverse                     |  0.188 ± 0.018 μs  |
| Transformed series_transform LogNormal logpdf/ForwardDiff                        |  0.457 ± 0.082 μs  |
| Transformed series_transform LogNormal logpdf/Mooncake forward                   |   7.84 ± 0.32 μs   |
| Transformed series_transform LogNormal logpdf/Mooncake reverse                   |    18 ± 3.2 μs     |
| Transformed series_transform LogNormal logpdf/ReverseDiff (tape)                 |   11.8 ± 0.58 μs   |
| Transformed thin LogNormal logpdf/Enzyme forward                                 |  3.68 ± 0.063 μs   |
| Transformed thin LogNormal logpdf/Enzyme reverse                                 |  0.189 ± 0.019 μs  |
| Transformed thin LogNormal logpdf/ForwardDiff                                    |  0.475 ± 0.082 μs  |
| Transformed thin LogNormal logpdf/Mooncake forward                               |    7.7 ± 0.3 μs    |
| Transformed thin LogNormal logpdf/Mooncake reverse                               |    17.8 ± 3 μs     |
| Transformed thin LogNormal logpdf/ReverseDiff (tape)                             |   11.8 ± 0.51 μs   |
| Weighted Affine LogNormal nested logpdf/Enzyme forward                           |   4.5 ± 0.092 μs   |
| Weighted Affine LogNormal nested logpdf/Enzyme reverse                           |  0.283 ± 0.025 μs  |
| Weighted Affine LogNormal nested logpdf/ForwardDiff                              |  0.719 ± 0.071 μs  |
| Weighted Affine LogNormal nested logpdf/Mooncake forward                         |   11.9 ± 0.62 μs   |
| Weighted Affine LogNormal nested logpdf/Mooncake reverse                         |    14.4 ± 1 μs     |
| Weighted Affine LogNormal nested logpdf/ReverseDiff (tape)                       |   14.5 ± 0.66 μs   |
| Weighted LogNormal observation-time weight logpdf/Enzyme forward                 |  4.31 ± 0.074 μs   |
| Weighted LogNormal observation-time weight logpdf/Enzyme reverse                 | 0.326 ± 0.0024 μs  |
| Weighted LogNormal observation-time weight logpdf/ForwardDiff                    |  0.504 ± 0.074 μs  |
| Weighted LogNormal observation-time weight logpdf/Mooncake forward               |   8.38 ± 0.39 μs   |
| Weighted LogNormal observation-time weight logpdf/Mooncake reverse               |    23 ± 2.8 μs     |
| Weighted LogNormal observation-time weight logpdf/ReverseDiff (tape)             |   13.9 ± 0.69 μs   |
| Weighted LogNormal scalar logpdf/Enzyme forward                                  |  4.29 ± 0.077 μs   |
| Weighted LogNormal scalar logpdf/Enzyme reverse                                  | 0.328 ± 0.0031 μs  |
| Weighted LogNormal scalar logpdf/ForwardDiff                                     |  0.506 ± 0.074 μs  |
| Weighted LogNormal scalar logpdf/Mooncake forward                                |   8.44 ± 0.41 μs   |
| Weighted LogNormal scalar logpdf/Mooncake reverse                                |   29.4 ± 3.2 μs    |
| Weighted LogNormal scalar logpdf/ReverseDiff (tape)                              |   13.5 ± 0.64 μs   |
| Weighted Sequential observed-total logpdf/Enzyme forward                         | 0.092 ± 0.0028 ms  |
| Weighted Sequential observed-total logpdf/Enzyme reverse                         |  0.228 ± 0.014 ms  |
| Weighted Sequential observed-total logpdf/ForwardDiff                            | 0.0631 ± 0.0013 ms |
| Weighted Sequential observed-total logpdf/ReverseDiff (tape)                     |   1.9 ± 0.32 ms    |

### Memory

| Benchmark                                                                        |     887b89c1cf5061...     |
|:-------------------------------------------------------------------------------- |:-------------------------:|
| Affine LogNormal scale+shift logpdf/Enzyme forward                               |   24  allocs: 0.953 kB    |
| Affine LogNormal scale+shift logpdf/Enzyme reverse                               |   2  allocs: 0.0938 kB    |
| Affine LogNormal scale+shift logpdf/ForwardDiff                                  |    7  allocs: 0.484 kB    |
| Affine LogNormal scale+shift logpdf/Mooncake forward                             |  0.112 k allocs: 5.56 kB  |
| Affine LogNormal scale+shift logpdf/Mooncake reverse                             |  0.269 k allocs: 12.4 kB  |
| Affine LogNormal scale+shift logpdf/ReverseDiff (tape)                           |  0.308 k allocs: 12.5 kB  |
| Modified LogNormal identity-link logpdf/Enzyme forward                           |    22  allocs: 0.75 kB    |
| Modified LogNormal identity-link logpdf/Enzyme reverse                           |    8  allocs: 1.38 kB     |
| Modified LogNormal identity-link logpdf/ForwardDiff                              |    7  allocs: 0.359 kB    |
| Modified LogNormal identity-link logpdf/Mooncake forward                         |  0.122 k allocs: 6.25 kB  |
| Modified LogNormal identity-link logpdf/Mooncake reverse                         | 0.453 k allocs: 0.0402 MB |
| Modified LogNormal identity-link logpdf/ReverseDiff (tape)                       |  0.585 k allocs: 21.6 kB  |
| Modified LogNormal log-link logpdf/Enzyme forward                                |    22  allocs: 0.75 kB    |
| Modified LogNormal log-link logpdf/Enzyme reverse                                |   2  allocs: 0.0781 kB    |
| Modified LogNormal log-link logpdf/ForwardDiff                                   |    7  allocs: 0.359 kB    |
| Modified LogNormal log-link logpdf/Mooncake forward                              |  0.116 k allocs: 5.73 kB  |
| Modified LogNormal log-link logpdf/Mooncake reverse                              | 0.407 k allocs: 0.0376 MB |
| Modified LogNormal log-link logpdf/ReverseDiff (tape)                            |  0.469 k allocs: 17.8 kB  |
| Modified discrete logit-link per-bin logpdf/Enzyme forward                       |  0.285 k allocs: 13.2 kB  |
| Modified discrete logit-link per-bin logpdf/Enzyme reverse                       |  0.112 k allocs: 9.47 kB  |
| Modified discrete logit-link per-bin logpdf/ForwardDiff                          |  0.062 k allocs: 5.36 kB  |
| Modified discrete logit-link per-bin logpdf/Mooncake forward                     | 0.896 k allocs: 0.0399 MB |
| Modified discrete logit-link per-bin logpdf/Mooncake reverse                     |  1.2 k allocs: 0.104 MB   |
| Modified discrete logit-link per-bin logpdf/ReverseDiff (tape)                   | 1.04 k allocs: 0.0419 MB  |
| Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme forward     |  0.204 k allocs: 6.84 kB  |
| Modified numeric quadrature clamped additive LogNormal logpdf/ForwardDiff        |  0.056 k allocs: 1.75 kB  |
| Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake forward   | 1.45 k allocs: 0.0668 MB  |
| Modified numeric quadrature clamped additive LogNormal logpdf/ReverseDiff (tape) |  10.1 k allocs: 0.392 MB  |
| Product{Weighted} LogNormal vector logpdf/Enzyme forward                         |  0.042 k allocs: 1.89 kB  |
| Product{Weighted} LogNormal vector logpdf/Enzyme reverse                         |   14  allocs: 0.859 kB    |
| Product{Weighted} LogNormal vector logpdf/ForwardDiff                            |    15  allocs: 1.06 kB    |
| Product{Weighted} LogNormal vector logpdf/Mooncake forward                       |  0.156 k allocs: 8.31 kB  |
| Product{Weighted} LogNormal vector logpdf/Mooncake reverse                       |  0.371 k allocs: 23.2 kB  |
| Product{Weighted} LogNormal vector logpdf/ReverseDiff (tape)                     |  0.261 k allocs: 10.7 kB  |
| Thinned convolved series sum/Enzyme forward                                      |  0.035 k allocs: 1.53 kB  |
| Thinned convolved series sum/Enzyme reverse                                      |   12  allocs: 0.672 kB    |
| Thinned convolved series sum/ForwardDiff                                         |   13  allocs: 0.922 kB    |
| Thinned convolved series sum/Mooncake forward                                    |  0.128 k allocs: 6.67 kB  |
| Thinned convolved series sum/Mooncake reverse                                    |  0.241 k allocs: 20.6 kB  |
| Thinned convolved series sum/ReverseDiff (tape)                                  |  0.527 k allocs: 20.5 kB  |
| Transformed cumulative LogNormal logpdf/Enzyme forward                           |   20  allocs: 0.641 kB    |
| Transformed cumulative LogNormal logpdf/Enzyme reverse                           |   2  allocs: 0.0781 kB    |
| Transformed cumulative LogNormal logpdf/ForwardDiff                              |    7  allocs: 0.266 kB    |
| Transformed cumulative LogNormal logpdf/Mooncake forward                         |  0.083 k allocs: 4.36 kB  |
| Transformed cumulative LogNormal logpdf/Mooncake reverse                         |   0.26 k allocs: 25 kB    |
| Transformed cumulative LogNormal logpdf/ReverseDiff (tape)                       |  0.263 k allocs: 10.6 kB  |
| Transformed series_transform LogNormal logpdf/Enzyme forward                     |   20  allocs: 0.641 kB    |
| Transformed series_transform LogNormal logpdf/Enzyme reverse                     |   2  allocs: 0.0781 kB    |
| Transformed series_transform LogNormal logpdf/ForwardDiff                        |    7  allocs: 0.266 kB    |
| Transformed series_transform LogNormal logpdf/Mooncake forward                   |  0.083 k allocs: 4.36 kB  |
| Transformed series_transform LogNormal logpdf/Mooncake reverse                   |   0.26 k allocs: 25 kB    |
| Transformed series_transform LogNormal logpdf/ReverseDiff (tape)                 |  0.263 k allocs: 10.6 kB  |
| Transformed thin LogNormal logpdf/Enzyme forward                                 |   20  allocs: 0.641 kB    |
| Transformed thin LogNormal logpdf/Enzyme reverse                                 |   2  allocs: 0.0781 kB    |
| Transformed thin LogNormal logpdf/ForwardDiff                                    |    7  allocs: 0.266 kB    |
| Transformed thin LogNormal logpdf/Mooncake forward                               |  0.083 k allocs: 4.36 kB  |
| Transformed thin LogNormal logpdf/Mooncake reverse                               |   0.26 k allocs: 25 kB    |
| Transformed thin LogNormal logpdf/ReverseDiff (tape)                             |  0.263 k allocs: 10.6 kB  |
| Weighted Affine LogNormal nested logpdf/Enzyme forward                           |    28  allocs: 1.03 kB    |
| Weighted Affine LogNormal nested logpdf/Enzyme reverse                           |   2  allocs: 0.0938 kB    |
| Weighted Affine LogNormal nested logpdf/ForwardDiff                              |    7  allocs: 0.516 kB    |
| Weighted Affine LogNormal nested logpdf/Mooncake forward                         |  0.125 k allocs: 6.53 kB  |
| Weighted Affine LogNormal nested logpdf/Mooncake reverse                         |  0.307 k allocs: 14.6 kB  |
| Weighted Affine LogNormal nested logpdf/ReverseDiff (tape)                       |  0.333 k allocs: 13.3 kB  |
| Weighted LogNormal observation-time weight logpdf/Enzyme forward                 |   24  allocs: 0.719 kB    |
| Weighted LogNormal observation-time weight logpdf/Enzyme reverse                 |   2  allocs: 0.0781 kB    |
| Weighted LogNormal observation-time weight logpdf/ForwardDiff                    |    7  allocs: 0.297 kB    |
| Weighted LogNormal observation-time weight logpdf/Mooncake forward               |  0.093 k allocs: 5.05 kB  |
| Weighted LogNormal observation-time weight logpdf/Mooncake reverse               | 0.307 k allocs: 0.0348 MB |
| Weighted LogNormal observation-time weight logpdf/ReverseDiff (tape)             |  0.294 k allocs: 11.7 kB  |
| Weighted LogNormal scalar logpdf/Enzyme forward                                  |   24  allocs: 0.719 kB    |
| Weighted LogNormal scalar logpdf/Enzyme reverse                                  |   2  allocs: 0.0781 kB    |
| Weighted LogNormal scalar logpdf/ForwardDiff                                     |    7  allocs: 0.297 kB    |
| Weighted LogNormal scalar logpdf/Mooncake forward                                |  0.097 k allocs: 5.39 kB  |
| Weighted LogNormal scalar logpdf/Mooncake reverse                                | 0.335 k allocs: 0.0447 MB |
| Weighted LogNormal scalar logpdf/ReverseDiff (tape)                              |  0.294 k allocs: 11.7 kB  |
| Weighted Sequential observed-total logpdf/Enzyme forward                         |  0.662 k allocs: 25.7 kB  |
| Weighted Sequential observed-total logpdf/Enzyme reverse                         |  1.61 k allocs: 0.074 MB  |
| Weighted Sequential observed-total logpdf/ForwardDiff                            |  0.198 k allocs: 10.1 kB  |
| Weighted Sequential observed-total logpdf/ReverseDiff (tape)                     | 0.0386 M allocs: 1.52 MB  |

## Affine

### Time

| Benchmark              | 887b89c1cf5061... |
|:---------------------- |:-----------------:|
| LogNormal/ccdf         |  2.74 ± 0.35 μs   |
| LogNormal/cdf          |  2.76 ± 0.35 μs   |
| LogNormal/construction |   3.5 ± 0.8 ns    |
| LogNormal/logpdf       |   2.2 ± 0.32 μs   |
| LogNormal/pdf          |  2.83 ± 0.32 μs   |
| LogNormal/quantile     | 0.368 ± 0.013 μs  |
| LogNormal/rand         |  1.02 ± 0.037 μs  |

### Memory

| Benchmark              |  887b89c1cf5061...  |
|:---------------------- |:-------------------:|
| LogNormal/ccdf         | 2  allocs: 0.906 kB |
| LogNormal/cdf          | 2  allocs: 0.906 kB |
| LogNormal/construction |   0  allocs: 0 B    |
| LogNormal/logpdf       | 2  allocs: 0.906 kB |
| LogNormal/pdf          | 2  allocs: 0.906 kB |
| LogNormal/quantile     | 2  allocs: 0.219 kB |
| LogNormal/rand         | 2  allocs: 0.906 kB |

## Baseline

### Time

| Benchmark              | 887b89c1cf5061... |
|:---------------------- |:-----------------:|
| LogNormal/ccdf         |  2.07 ± 0.35 μs   |
| LogNormal/cdf          |  2.05 ± 0.35 μs   |
| LogNormal/construction |    1.35 ± 0 ns    |
| LogNormal/logpdf       |  1.33 ± 0.31 μs   |
| LogNormal/pdf          |   1.85 ± 0.3 μs   |
| LogNormal/quantile     | 0.351 ± 0.011 μs  |
| LogNormal/rand         | 0.888 ± 0.041 μs  |

### Memory

| Benchmark              |  887b89c1cf5061...  |
|:---------------------- |:-------------------:|
| LogNormal/ccdf         | 2  allocs: 0.906 kB |
| LogNormal/cdf          | 2  allocs: 0.906 kB |
| LogNormal/construction |   0  allocs: 0 B    |
| LogNormal/logpdf       | 2  allocs: 0.906 kB |
| LogNormal/pdf          | 2  allocs: 0.906 kB |
| LogNormal/quantile     | 2  allocs: 0.219 kB |
| LogNormal/rand         | 2  allocs: 0.906 kB |

## Modified

### Time

| Benchmark                 |  887b89c1cf5061...  |
|:------------------------- |:-------------------:|
| IdentityLink/ccdf         |   4.78 ± 0.55 μs    |
| IdentityLink/cdf          |   5.01 ± 0.05 μs    |
| IdentityLink/construction |    2.7 ± 0.01 ns    |
| IdentityLink/logpdf       |   8.24 ± 0.043 μs   |
| IdentityLink/pdf          |   9.08 ± 0.28 μs    |
| IdentityLink/quantile     | 0.0957 ± 0.00012 ms |
| IdentityLink/rand         |  0.486 ± 0.013 ms   |
| LogLink/ccdf              |   4.94 ± 0.15 μs    |
| LogLink/cdf               |   5.38 ± 0.052 μs   |
| LogLink/construction      |   2.44 ± 0.01 ns    |
| LogLink/logpdf            |   6.48 ± 0.026 μs   |
| LogLink/pdf               |   7.5 ± 0.038 μs    |
| LogLink/quantile          |  0.689 ± 0.018 μs   |
| LogLink/rand              |    4.1 ± 0.34 μs    |

### Memory

| Benchmark                 |  887b89c1cf5061...  |
|:------------------------- |:-------------------:|
| IdentityLink/ccdf         | 2  allocs: 0.906 kB |
| IdentityLink/cdf          | 2  allocs: 0.906 kB |
| IdentityLink/construction |   0  allocs: 0 B    |
| IdentityLink/logpdf       | 2  allocs: 0.906 kB |
| IdentityLink/pdf          | 2  allocs: 0.906 kB |
| IdentityLink/quantile     | 2  allocs: 0.219 kB |
| IdentityLink/rand         | 2  allocs: 0.906 kB |
| LogLink/ccdf              | 2  allocs: 0.906 kB |
| LogLink/cdf               | 2  allocs: 0.906 kB |
| LogLink/construction      |   0  allocs: 0 B    |
| LogLink/logpdf            | 2  allocs: 0.906 kB |
| LogLink/pdf               | 2  allocs: 0.906 kB |
| LogLink/quantile          | 2  allocs: 0.219 kB |
| LogLink/rand              | 2  allocs: 0.906 kB |

## Transformed

### Time

| Benchmark               | 887b89c1cf5061... |
|:----------------------- |:-----------------:|
| cumulative/cdf          |  2.06 ± 0.35 μs   |
| cumulative/construction |  2.43 ± 0.009 ns  |
| cumulative/logpdf       |   1.34 ± 0.3 μs   |
| cumulative/rand         | 0.882 ± 0.039 μs  |
| thin/cdf                |  2.08 ± 0.34 μs   |
| thin/construction       |  2.7 ± 0.001 ns   |
| thin/logpdf             |  1.34 ± 0.31 μs   |
| thin/rand               | 0.879 ± 0.042 μs  |

### Memory

| Benchmark               |  887b89c1cf5061...  |
|:----------------------- |:-------------------:|
| cumulative/cdf          | 2  allocs: 0.906 kB |
| cumulative/construction |   0  allocs: 0 B    |
| cumulative/logpdf       | 2  allocs: 0.906 kB |
| cumulative/rand         | 2  allocs: 0.906 kB |
| thin/cdf                | 2  allocs: 0.906 kB |
| thin/construction       |   0  allocs: 0 B    |
| thin/logpdf             | 2  allocs: 0.906 kB |
| thin/rand               | 2  allocs: 0.906 kB |

## Weighted

### Time

| Benchmark            | 887b89c1cf5061... |
|:-------------------- |:-----------------:|
| Product/construction |  0.203 ± 0.31 μs  |
| Product/logpdf       |  2.51 ± 0.22 μs   |
| scalar/construction  |  2.43 ± 0.01 ns   |
| scalar/logpdf        |  1.32 ± 0.32 μs   |

### Memory

| Benchmark            |  887b89c1cf5061...  |
|:-------------------- |:-------------------:|
| Product/construction | 3  allocs: 2.45 kB  |
| Product/logpdf       | 6  allocs: 2.72 kB  |
| scalar/construction  |   0  allocs: 0 B    |
| scalar/logpdf        | 2  allocs: 0.906 kB |

## time_to_load

### Time

| Benchmark    | 887b89c1cf5061... |
|:------------ |:-----------------:|
| time_to_load | 0.468 ± 0.0052 s  |

### Memory

| Benchmark    |   887b89c1cf5061...   |
|:------------ |:---------------------:|
| time_to_load | 0.2 k allocs: 11.8 kB |

## Per-benchmark timelines

&lt;details&gt; &lt;summary&gt;Show 7 plots&lt;/summary&gt;

&lt;/details&gt;

## About these benchmarks

`ModifiedDistributions` benchmarks each modifier's hot paths so wrapper overhead is visible and regressions are caught on every pull request.

The suite (`benchmark/benchmarks.jl`) evaluates construction, `logpdf`, `pdf`, `cdf`/`ccdf`, `quantile` and `rand` for every modifier around the same base LogNormal, with the bare base as the shared baseline floor:
- `Baseline`: the bare base LogNormal.

- `Affine`: the change-of-variables paths through `Y = scale * X + shift`.

- `Weighted`: the `logpdf` weight paths, scalar and the vectorised `Product{Weighted}` form.

- `Transformed`: `thin` and `cumulative`, whose forward ops are transparent to every distribution method, so these rows should sit on the baseline.

- `Modified`: the hazard modification on both analytic links; the identity-link `quantile` and `rand` exercise the monotone-bisection cdf inversion, the one non-closed-form path.

- `AD gradients`: `DifferentiationInterface.gradient` of every `test/ADFixtures` scenario across the ForwardDiff, ReverseDiff, Mooncake and Enzyme backends, sharing the fixtures that drive the AD test suite.

Run the suite locally with `task benchmark`, or compare against `main` with `task benchmark-compare` (see `benchmark/README.md`). On pull requests the [benchmark workflow](https://github.com/EpiAware/ModifiedDistributions.jl/blob/main/.github/workflows/benchmark.yaml) benchmarks head and base in separate jobs and posts a single comparison comment. Pushes to `main` and tags append to the performance history shown below.
