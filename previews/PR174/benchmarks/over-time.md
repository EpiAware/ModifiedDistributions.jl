# Performance over time

How `ModifiedDistributions`'s benchmark suites have moved across recent revisions: an overall summary across the package first, then one section per suite.

## Summary

Each benchmark suite's headline timing across recent revisions.

_Not enough comparable revisions to compute ratios yet — the summary populates once a second revision is benchmarked._

_Tables below show the most recent 1 revision, columns labelled by commit date._

## AD gradients

### Time

| Benchmark                                                                        | 2b8d4ce9616d7b...  |
|:-------------------------------------------------------------------------------- |:------------------:|
| Affine LogNormal scale+shift logpdf/Enzyme forward                               |   4.72 ± 0.15 μs   |
| Affine LogNormal scale+shift logpdf/Enzyme reverse                               |  0.239 ± 0.018 μs  |
| Affine LogNormal scale+shift logpdf/ForwardDiff                                  |  0.754 ± 0.038 μs  |
| Affine LogNormal scale+shift logpdf/Mooncake forward                             |   12.3 ± 0.44 μs   |
| Affine LogNormal scale+shift logpdf/Mooncake reverse                             |   13.6 ± 0.76 μs   |
| Affine LogNormal scale+shift logpdf/ReverseDiff (tape)                           |   16.7 ± 1.1 μs    |
| Modified LogNormal identity-link logpdf/Enzyme forward                           |  5.01 ± 0.061 μs   |
| Modified LogNormal identity-link logpdf/Enzyme reverse                           |    1.6 ± 0.4 μs    |
| Modified LogNormal identity-link logpdf/ForwardDiff                              |  0.915 ± 0.075 μs  |
| Modified LogNormal identity-link logpdf/Mooncake forward                         |   17.3 ± 0.61 μs   |
| Modified LogNormal identity-link logpdf/Mooncake reverse                         | 0.0329 ± 0.0042 ms |
| Modified LogNormal identity-link logpdf/ReverseDiff (tape)                       |   30.9 ± 1.5 μs    |
| Modified LogNormal log-link logpdf/Enzyme forward                                |  4.88 ± 0.069 μs   |
| Modified LogNormal log-link logpdf/Enzyme reverse                                | 0.657 ± 0.0034 μs  |
| Modified LogNormal log-link logpdf/ForwardDiff                                   |  0.811 ± 0.054 μs  |
| Modified LogNormal log-link logpdf/Mooncake forward                              |   16.4 ± 0.59 μs   |
| Modified LogNormal log-link logpdf/Mooncake reverse                              | 0.032 ± 0.0052 ms  |
| Modified LogNormal log-link logpdf/ReverseDiff (tape)                            |   26.8 ± 1.6 μs    |
| Modified discrete logit-link per-bin logpdf/Enzyme forward                       |   10.1 ± 1.2 μs    |
| Modified discrete logit-link per-bin logpdf/Enzyme reverse                       |   11.9 ± 2.2 μs    |
| Modified discrete logit-link per-bin logpdf/ForwardDiff                          |   3.21 ± 0.55 μs   |
| Modified discrete logit-link per-bin logpdf/Mooncake forward                     | 0.0515 ± 0.0083 ms |
| Modified discrete logit-link per-bin logpdf/Mooncake reverse                     | 0.0934 ± 0.0092 ms |
| Modified discrete logit-link per-bin logpdf/ReverseDiff (tape)                   | 0.045 ± 0.0043 ms  |
| Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme forward     | 0.162 ± 0.0015 ms  |
| Modified numeric quadrature clamped additive LogNormal logpdf/ForwardDiff        | 0.132 ± 0.00097 ms |
| Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake forward   |   0.7 ± 0.014 ms   |
| Modified numeric quadrature clamped additive LogNormal logpdf/ReverseDiff (tape) |  0.688 ± 0.064 ms  |
| Product{Weighted} LogNormal vector logpdf/Enzyme forward                         |   5.73 ± 0.27 μs   |
| Product{Weighted} LogNormal vector logpdf/Enzyme reverse                         |   1.06 ± 0.13 μs   |
| Product{Weighted} LogNormal vector logpdf/ForwardDiff                            |  0.812 ± 0.061 μs  |
| Product{Weighted} LogNormal vector logpdf/Mooncake forward                       |   14.3 ± 0.83 μs   |
| Product{Weighted} LogNormal vector logpdf/Mooncake reverse                       |   21.2 ± 1.1 μs    |
| Product{Weighted} LogNormal vector logpdf/ReverseDiff (tape)                     |   13.6 ± 0.81 μs   |
| Thinned convolved series sum/Enzyme forward                                      |   7.52 ± 0.29 μs   |
| Thinned convolved series sum/Enzyme reverse                                      |   3.19 ± 0.12 μs   |
| Thinned convolved series sum/ForwardDiff                                         |  2.86 ± 0.055 μs   |
| Thinned convolved series sum/Mooncake forward                                    |   17.2 ± 0.89 μs   |
| Thinned convolved series sum/Mooncake reverse                                    |   23.1 ± 2.4 μs    |
| Thinned convolved series sum/ReverseDiff (tape)                                  | 0.0331 ± 0.0017 ms |
| Transformed cumulative LogNormal logpdf/Enzyme forward                           |  4.58 ± 0.061 μs   |
| Transformed cumulative LogNormal logpdf/Enzyme reverse                           |  0.177 ± 0.018 μs  |
| Transformed cumulative LogNormal logpdf/ForwardDiff                              |  0.546 ± 0.065 μs  |
| Transformed cumulative LogNormal logpdf/Mooncake forward                         |   8.55 ± 0.3 μs    |
| Transformed cumulative LogNormal logpdf/Mooncake reverse                         |   19.3 ± 1.4 μs    |
| Transformed cumulative LogNormal logpdf/ReverseDiff (tape)                       |   14.5 ± 0.67 μs   |
| Transformed series_transform LogNormal logpdf/Enzyme forward                     |  4.57 ± 0.059 μs   |
| Transformed series_transform LogNormal logpdf/Enzyme reverse                     |  0.176 ± 0.018 μs  |
| Transformed series_transform LogNormal logpdf/ForwardDiff                        |  0.536 ± 0.065 μs  |
| Transformed series_transform LogNormal logpdf/Mooncake forward                   |   8.57 ± 0.27 μs   |
| Transformed series_transform LogNormal logpdf/Mooncake reverse                   |    19.1 ± 5 μs     |
| Transformed series_transform LogNormal logpdf/ReverseDiff (tape)                 |   14.4 ± 0.71 μs   |
| Transformed thin LogNormal logpdf/Enzyme forward                                 |   4.57 ± 0.1 μs    |
| Transformed thin LogNormal logpdf/Enzyme reverse                                 |  0.176 ± 0.018 μs  |
| Transformed thin LogNormal logpdf/ForwardDiff                                    |  0.53 ± 0.066 μs   |
| Transformed thin LogNormal logpdf/Mooncake forward                               |   8.49 ± 0.31 μs   |
| Transformed thin LogNormal logpdf/Mooncake reverse                               |   19.6 ± 5.1 μs    |
| Transformed thin LogNormal logpdf/ReverseDiff (tape)                             |   14.5 ± 0.73 μs   |
| Weighted Affine LogNormal nested logpdf/Enzyme forward                           |   5.55 ± 0.12 μs   |
| Weighted Affine LogNormal nested logpdf/Enzyme reverse                           |  0.266 ± 0.023 μs  |
| Weighted Affine LogNormal nested logpdf/ForwardDiff                              |  0.754 ± 0.036 μs  |
| Weighted Affine LogNormal nested logpdf/Mooncake forward                         |   12.9 ± 0.54 μs   |
| Weighted Affine LogNormal nested logpdf/Mooncake reverse                         |   15.5 ± 0.8 μs    |
| Weighted Affine LogNormal nested logpdf/ReverseDiff (tape)                       |   18.3 ± 1.1 μs    |
| Weighted LogNormal observation-time weight logpdf/Enzyme forward                 |  5.33 ± 0.066 μs   |
| Weighted LogNormal observation-time weight logpdf/Enzyme reverse                 | 0.333 ± 0.0054 μs  |
| Weighted LogNormal observation-time weight logpdf/ForwardDiff                    |  0.572 ± 0.059 μs  |
| Weighted LogNormal observation-time weight logpdf/Mooncake forward               |   8.97 ± 0.33 μs   |
| Weighted LogNormal observation-time weight logpdf/Mooncake reverse               |   24.7 ± 3.1 μs    |
| Weighted LogNormal observation-time weight logpdf/ReverseDiff (tape)             |   16.6 ± 0.93 μs   |
| Weighted LogNormal scalar logpdf/Enzyme forward                                  |  5.33 ± 0.073 μs   |
| Weighted LogNormal scalar logpdf/Enzyme reverse                                  | 0.334 ± 0.0038 μs  |
| Weighted LogNormal scalar logpdf/ForwardDiff                                     |  0.57 ± 0.058 μs   |
| Weighted LogNormal scalar logpdf/Mooncake forward                                |   9.05 ± 0.31 μs   |
| Weighted LogNormal scalar logpdf/Mooncake reverse                                |    30.6 ± 3 μs     |
| Weighted LogNormal scalar logpdf/ReverseDiff (tape)                              |   16.5 ± 0.83 μs   |
| Weighted Sequential observed-total logpdf/Enzyme forward                         | 0.102 ± 0.0036 ms  |
| Weighted Sequential observed-total logpdf/Enzyme reverse                         |  0.247 ± 0.014 ms  |
| Weighted Sequential observed-total logpdf/ForwardDiff                            | 0.0643 ± 0.0015 ms |
| Weighted Sequential observed-total logpdf/ReverseDiff (tape)                     |   2.36 ± 0.18 ms   |

### Memory

| Benchmark                                                                        |     2b8d4ce9616d7b...     |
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

| Benchmark              | 2b8d4ce9616d7b... |
|:---------------------- |:-----------------:|
| LogNormal/ccdf         |  4.01 ± 0.32 μs   |
| LogNormal/cdf          |  4.03 ± 0.31 μs   |
| LogNormal/construction |  2.69 ± 0.084 ns  |
| LogNormal/logpdf       |  2.27 ± 0.29 μs   |
| LogNormal/pdf          |  2.86 ± 0.29 μs   |
| LogNormal/quantile     | 0.361 ± 0.012 μs  |
| LogNormal/rand         |  2.13 ± 0.29 μs   |

### Memory

| Benchmark              |  2b8d4ce9616d7b...  |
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

| Benchmark              | 2b8d4ce9616d7b... |
|:---------------------- |:-----------------:|
| LogNormal/ccdf         |  3.84 ± 0.26 μs   |
| LogNormal/cdf          |  3.83 ± 0.32 μs   |
| LogNormal/construction |  1.35 ± 0.014 ns  |
| LogNormal/logpdf       |  1.46 ± 0.27 μs   |
| LogNormal/pdf          |  1.83 ± 0.26 μs   |
| LogNormal/quantile     | 0.346 ± 0.012 μs  |
| LogNormal/rand         | 0.945 ± 0.033 μs  |

### Memory

| Benchmark              |  2b8d4ce9616d7b...  |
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

| Benchmark                 | 2b8d4ce9616d7b...  |
|:------------------------- |:------------------:|
| IdentityLink/ccdf         |   5.07 ± 0.17 μs   |
| IdentityLink/cdf          |  5.49 ± 0.069 μs   |
| IdentityLink/construction |  3.03 ± 0.006 ns   |
| IdentityLink/logpdf       |  9.66 ± 0.066 μs   |
| IdentityLink/pdf          |  10.9 ± 0.048 μs   |
| IdentityLink/quantile     | 0.122 ± 0.00016 ms |
| IdentityLink/rand         |  0.615 ± 0.018 ms  |
| LogLink/ccdf              |  5.66 ± 0.062 μs   |
| LogLink/cdf               |  6.14 ± 0.046 μs   |
| LogLink/construction      |  2.35 ± 0.004 ns   |
| LogLink/logpdf            |  6.36 ± 0.049 μs   |
| LogLink/pdf               |  7.52 ± 0.049 μs   |
| LogLink/quantile          |  0.725 ± 0.023 μs  |
| LogLink/rand              |   4.52 ± 0.23 μs   |

### Memory

| Benchmark                 |  2b8d4ce9616d7b...  |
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

| Benchmark               | 2b8d4ce9616d7b... |
|:----------------------- |:-----------------:|
| cumulative/cdf          |  3.83 ± 0.32 μs   |
| cumulative/construction |  2.36 ± 0.017 ns  |
| cumulative/logpdf       |  1.45 ± 0.26 μs   |
| cumulative/rand         | 0.945 ± 0.026 μs  |
| thin/cdf                |  3.83 ± 0.32 μs   |
| thin/construction       |  2.71 ± 0.007 ns  |
| thin/logpdf             |  1.44 ± 0.28 μs   |
| thin/rand               | 0.945 ± 0.026 μs  |

### Memory

| Benchmark               |  2b8d4ce9616d7b...  |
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

| Benchmark            | 2b8d4ce9616d7b... |
|:-------------------- |:-----------------:|
| Product/construction | 0.352 ± 0.092 μs  |
| Product/logpdf       |  2.51 ± 0.19 μs   |
| scalar/construction  |  2.69 ± 0.005 ns  |
| scalar/logpdf        |  1.43 ± 0.27 μs   |

### Memory

| Benchmark            |  2b8d4ce9616d7b...  |
|:-------------------- |:-------------------:|
| Product/construction | 3  allocs: 2.45 kB  |
| Product/logpdf       | 6  allocs: 2.72 kB  |
| scalar/construction  |   0  allocs: 0 B    |
| scalar/logpdf        | 2  allocs: 0.906 kB |

## time_to_load

### Time

| Benchmark    | 2b8d4ce9616d7b... |
|:------------ |:-----------------:|
| time_to_load | 0.578 ± 0.0016 s  |

### Memory

| Benchmark    |   2b8d4ce9616d7b...   |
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
