# Performance over time

How `ModifiedDistributions`'s benchmark suites have moved across recent revisions: an overall summary across the package first, then one section per suite.

## Summary

Each benchmark suite's headline timing across recent revisions.

_Not enough comparable revisions to compute ratios yet — the summary populates once a second revision is benchmarked._

_Tables below show the most recent 1 revision, columns labelled by commit date._

## AD gradients

### Time

| Benchmark                                                                                        |  ccd2119cbd4b54...  |
|:------------------------------------------------------------------------------------------------ |:-------------------:|
| Affine LogNormal scale+shift logpdf/Enzyme forward                                               |   3.83 ± 0.099 μs   |
| Affine LogNormal scale+shift logpdf/Enzyme reverse                                               |   0.241 ± 0.01 μs   |
| Affine LogNormal scale+shift logpdf/ForwardDiff                                                  |   0.521 ± 0.01 μs   |
| Affine LogNormal scale+shift logpdf/Mooncake forward                                             |   11.2 ± 0.83 μs    |
| Affine LogNormal scale+shift logpdf/Mooncake reverse                                             |   12.7 ± 0.92 μs    |
| Affine LogNormal scale+shift logpdf/ReverseDiff (tape)                                           |    13.3 ± 1.2 μs    |
| Convolved Modified Gamma+LogNormal cdf/Enzyme forward                                            | 0.0397 ± 0.00086 ms |
| Convolved Modified Gamma+LogNormal cdf/Enzyme reverse                                            | 0.0426 ± 0.0022 ms  |
| Convolved Modified Gamma+LogNormal cdf/ForwardDiff                                               |   30.9 ± 0.76 μs    |
| Convolved Modified Gamma+LogNormal cdf/Mooncake forward                                          |  0.158 ± 0.0096 ms  |
| Convolved Modified Gamma+LogNormal cdf/Mooncake reverse                                          |  0.146 ± 0.018 ms   |
| Convolved Modified Gamma+LogNormal cdf/ReverseDiff (tape)                                        |  0.327 ± 0.043 ms   |
| Modified LogNormal identity-link logpdf/Enzyme forward                                           |   4.12 ± 0.09 μs    |
| Modified LogNormal identity-link logpdf/Enzyme reverse                                           |   1.18 ± 0.16 μs    |
| Modified LogNormal identity-link logpdf/ForwardDiff                                              |   0.822 ± 0.01 μs   |
| Modified LogNormal identity-link logpdf/Mooncake forward                                         |   15.5 ± 0.69 μs    |
| Modified LogNormal identity-link logpdf/Mooncake reverse                                         |    31.1 ± 4.8 μs    |
| Modified LogNormal identity-link logpdf/ReverseDiff (tape)                                       |   26.5 ± 0.84 μs    |
| Modified LogNormal log-link logpdf/Enzyme forward                                                |     4 ± 0.08 μs     |
| Modified LogNormal log-link logpdf/Enzyme reverse                                                |   0.591 ± 0.01 μs   |
| Modified LogNormal log-link logpdf/ForwardDiff                                                   |   0.681 ± 0.01 μs   |
| Modified LogNormal log-link logpdf/Mooncake forward                                              |   14.7 ± 0.61 μs    |
| Modified LogNormal log-link logpdf/Mooncake reverse                                              |    30.3 ± 4.4 μs    |
| Modified LogNormal log-link logpdf/ReverseDiff (tape)                                            |   21.6 ± 0.72 μs    |
| Modified clamped additive LogNormal base and effect logpdf/Enzyme forward                        | 0.0954 ± 0.00056 ms |
| Modified clamped additive LogNormal base and effect logpdf/Enzyme reverse                        |  0.109 ± 0.0083 ms  |
| Modified clamped additive LogNormal base and effect logpdf/ForwardDiff                           | 0.079 ± 0.00028 ms  |
| Modified clamped additive LogNormal base and effect logpdf/Mooncake forward                      |  0.805 ± 0.009 ms   |
| Modified clamped additive LogNormal base and effect logpdf/Mooncake reverse                      |  0.937 ± 0.036 ms   |
| Modified clamped additive LogNormal base and effect logpdf/ReverseDiff (tape)                    |  0.133 ± 0.0081 ms  |
| Modified discrete logit-link per-bin logpdf/Enzyme forward                                       |     8.06 ± 1 μs     |
| Modified discrete logit-link per-bin logpdf/Enzyme reverse                                       |   8.26 ± 0.84 μs    |
| Modified discrete logit-link per-bin logpdf/ForwardDiff                                          |   1.68 ± 0.25 μs    |
| Modified discrete logit-link per-bin logpdf/Mooncake forward                                     |  0.0499 ± 0.01 ms   |
| Modified discrete logit-link per-bin logpdf/Mooncake reverse                                     |  0.0898 ± 0.012 ms  |
| Modified discrete logit-link per-bin logpdf/ReverseDiff (tape)                                   | 0.0369 ± 0.0016 ms  |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Enzyme forward     |  0.13 ± 0.0019 ms   |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Enzyme reverse     |  0.156 ± 0.0017 ms  |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/ForwardDiff        | 0.103 ± 0.00082 ms  |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Mooncake forward   |   0.666 ± 0.02 ms   |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Mooncake reverse   |  0.532 ± 0.049 ms   |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/ReverseDiff (tape) |  0.618 ± 0.094 ms   |
| Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme forward                     |  0.133 ± 0.001 ms   |
| Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme reverse                     |  0.162 ± 0.0019 ms  |
| Modified numeric quadrature clamped additive LogNormal logpdf/ForwardDiff                        | 0.109 ± 0.00064 ms  |
| Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake forward                   |  0.425 ± 0.014 ms   |
| Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake reverse                   |  0.497 ± 0.045 ms   |
| Modified numeric quadrature clamped additive LogNormal logpdf/ReverseDiff (tape)                 |   0.199 ± 0.02 ms   |
| Modified numeric quadrature clamped additive LogNormal query logccdf/Enzyme forward              | 0.0428 ± 0.00054 ms |
| Modified numeric quadrature clamped additive LogNormal query logccdf/Enzyme reverse              | 0.0491 ± 0.00078 ms |
| Modified numeric quadrature clamped additive LogNormal query logccdf/ForwardDiff                 | 0.0346 ± 0.00043 ms |
| Modified numeric quadrature clamped additive LogNormal query logccdf/Mooncake forward            |  0.137 ± 0.0024 ms  |
| Modified numeric quadrature clamped additive LogNormal query logccdf/Mooncake reverse            |  0.156 ± 0.014 ms   |
| Modified numeric quadrature clamped additive LogNormal query logccdf/ReverseDiff (tape)          | 0.0345 ± 0.00038 ms |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Enzyme forward          |    21 ± 0.29 μs     |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Enzyme reverse          |   26.2 ± 0.44 μs    |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/ForwardDiff             |    14.6 ± 0.2 μs    |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Mooncake forward        | 0.0697 ± 0.0015 ms  |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Mooncake reverse        | 0.0843 ± 0.0086 ms  |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/ReverseDiff (tape)      |  0.104 ± 0.017 ms   |
| Product{Weighted} LogNormal vector logpdf/Enzyme forward                                         |   3.94 ± 0.25 μs    |
| Product{Weighted} LogNormal vector logpdf/Enzyme reverse                                         |   0.817 ± 0.55 μs   |
| Product{Weighted} LogNormal vector logpdf/ForwardDiff                                            |  0.457 ± 0.059 μs   |
| Product{Weighted} LogNormal vector logpdf/Mooncake forward                                       |   10.9 ± 0.63 μs    |
| Product{Weighted} LogNormal vector logpdf/Mooncake reverse                                       |    17.2 ± 1.4 μs    |
| Product{Weighted} LogNormal vector logpdf/ReverseDiff (tape)                                     |   9.64 ± 0.48 μs    |
| Transformed cumulative LogNormal logpdf/Enzyme forward                                           |   3.75 ± 0.07 μs    |
| Transformed cumulative LogNormal logpdf/Enzyme reverse                                           |   0.191 ± 0.01 μs   |
| Transformed cumulative LogNormal logpdf/ForwardDiff                                              |   0.44 ± 0.01 μs    |
| Transformed cumulative LogNormal logpdf/Mooncake forward                                         |    7.84 ± 1.3 μs    |
| Transformed cumulative LogNormal logpdf/Mooncake reverse                                         |     17.7 ± 4 μs     |
| Transformed cumulative LogNormal logpdf/ReverseDiff (tape)                                       |   11.6 ± 0.42 μs    |
| Transformed series_transform LogNormal logpdf/Enzyme forward                                     |   3.76 ± 0.08 μs    |
| Transformed series_transform LogNormal logpdf/Enzyme reverse                                     |   0.191 ± 0.01 μs   |
| Transformed series_transform LogNormal logpdf/ForwardDiff                                        |   0.431 ± 0.01 μs   |
| Transformed series_transform LogNormal logpdf/Mooncake forward                                   |   7.56 ± 0.37 μs    |
| Transformed series_transform LogNormal logpdf/Mooncake reverse                                   |     17.7 ± 4 μs     |
| Transformed series_transform LogNormal logpdf/ReverseDiff (tape)                                 |   11.5 ± 0.39 μs    |
| Transformed thin LogNormal logpdf/Enzyme forward                                                 |   3.77 ± 0.071 μs   |
| Transformed thin LogNormal logpdf/Enzyme reverse                                                 |   0.191 ± 0.01 μs   |
| Transformed thin LogNormal logpdf/ForwardDiff                                                    |   0.45 ± 0.01 μs    |
| Transformed thin LogNormal logpdf/Mooncake forward                                               |   7.67 ± 0.45 μs    |
| Transformed thin LogNormal logpdf/Mooncake reverse                                               |    17.7 ± 4.3 μs    |
| Transformed thin LogNormal logpdf/ReverseDiff (tape)                                             |   11.7 ± 0.63 μs    |
| Weighted Affine LogNormal nested logpdf/Enzyme forward                                           |   6.09 ± 0.08 μs    |
| Weighted Affine LogNormal nested logpdf/Enzyme reverse                                           |   0.37 ± 0.01 μs    |
| Weighted Affine LogNormal nested logpdf/ForwardDiff                                              |  0.671 ± 0.021 μs   |
| Weighted Affine LogNormal nested logpdf/Mooncake forward                                         |   15.2 ± 0.53 μs    |
| Weighted Affine LogNormal nested logpdf/Mooncake reverse                                         |   17.4 ± 0.83 μs    |
| Weighted Affine LogNormal nested logpdf/ReverseDiff (tape)                                       |    17.9 ± 0.4 μs    |
| Weighted LogNormal observation-time weight logpdf/Enzyme forward                                 |    5.8 ± 0.07 μs    |
| Weighted LogNormal observation-time weight logpdf/Enzyme reverse                                 |    0.451 ± 0 μs     |
| Weighted LogNormal observation-time weight logpdf/ForwardDiff                                    |    0.561 ± 0 μs     |
| Weighted LogNormal observation-time weight logpdf/Mooncake forward                               |   10.4 ± 0.45 μs    |
| Weighted LogNormal observation-time weight logpdf/Mooncake reverse                               |    28.5 ± 2.9 μs    |
| Weighted LogNormal observation-time weight logpdf/ReverseDiff (tape)                             |   16.8 ± 0.81 μs    |
| Weighted LogNormal scalar logpdf/Enzyme forward                                                  |   5.8 ± 0.061 μs    |
| Weighted LogNormal scalar logpdf/Enzyme reverse                                                  |   0.451 ± 0.01 μs   |
| Weighted LogNormal scalar logpdf/ForwardDiff                                                     |   0.571 ± 0.02 μs   |
| Weighted LogNormal scalar logpdf/Mooncake forward                                                |   10.6 ± 0.41 μs    |
| Weighted LogNormal scalar logpdf/Mooncake reverse                                                | 0.0351 ± 0.0036 ms  |
| Weighted LogNormal scalar logpdf/ReverseDiff (tape)                                              |   16.7 ± 0.38 μs    |
| Weighted Sequential observed-total logpdf/Enzyme forward                                         |  0.118 ± 0.0028 ms  |
| Weighted Sequential observed-total logpdf/Enzyme reverse                                         |   0.29 ± 0.025 ms   |
| Weighted Sequential observed-total logpdf/ForwardDiff                                            |  0.0797 ± 0.001 ms  |
| Weighted Sequential observed-total logpdf/ReverseDiff (tape)                                     |   2.27 ± 0.083 ms   |

### Memory

| Benchmark                                                                                        |     ccd2119cbd4b54...     |
|:------------------------------------------------------------------------------------------------ |:-------------------------:|
| Affine LogNormal scale+shift logpdf/Enzyme forward                                               |   24  allocs: 0.953 kB    |
| Affine LogNormal scale+shift logpdf/Enzyme reverse                                               |   2  allocs: 0.0938 kB    |
| Affine LogNormal scale+shift logpdf/ForwardDiff                                                  |    7  allocs: 0.484 kB    |
| Affine LogNormal scale+shift logpdf/Mooncake forward                                             |  0.112 k allocs: 5.56 kB  |
| Affine LogNormal scale+shift logpdf/Mooncake reverse                                             |  0.269 k allocs: 12.4 kB  |
| Affine LogNormal scale+shift logpdf/ReverseDiff (tape)                                           |  0.308 k allocs: 12.5 kB  |
| Convolved Modified Gamma+LogNormal cdf/Enzyme forward                                            |  0.034 k allocs: 1.44 kB  |
| Convolved Modified Gamma+LogNormal cdf/Enzyme reverse                                            |    13  allocs: 1.67 kB    |
| Convolved Modified Gamma+LogNormal cdf/ForwardDiff                                               |   10  allocs: 0.531 kB    |
| Convolved Modified Gamma+LogNormal cdf/Mooncake forward                                          |   0.18 k allocs: 8.5 kB   |
| Convolved Modified Gamma+LogNormal cdf/Mooncake reverse                                          | 0.785 k allocs: 0.123 MB  |
| Convolved Modified Gamma+LogNormal cdf/ReverseDiff (tape)                                        |  7.77 k allocs: 0.296 MB  |
| Modified LogNormal identity-link logpdf/Enzyme forward                                           |    22  allocs: 0.75 kB    |
| Modified LogNormal identity-link logpdf/Enzyme reverse                                           |    8  allocs: 1.38 kB     |
| Modified LogNormal identity-link logpdf/ForwardDiff                                              |    7  allocs: 0.359 kB    |
| Modified LogNormal identity-link logpdf/Mooncake forward                                         |  0.122 k allocs: 6.25 kB  |
| Modified LogNormal identity-link logpdf/Mooncake reverse                                         | 0.453 k allocs: 0.0402 MB |
| Modified LogNormal identity-link logpdf/ReverseDiff (tape)                                       |  0.585 k allocs: 21.6 kB  |
| Modified LogNormal log-link logpdf/Enzyme forward                                                |    22  allocs: 0.75 kB    |
| Modified LogNormal log-link logpdf/Enzyme reverse                                                |   2  allocs: 0.0781 kB    |
| Modified LogNormal log-link logpdf/ForwardDiff                                                   |    7  allocs: 0.359 kB    |
| Modified LogNormal log-link logpdf/Mooncake forward                                              |  0.116 k allocs: 5.73 kB  |
| Modified LogNormal log-link logpdf/Mooncake reverse                                              | 0.407 k allocs: 0.0376 MB |
| Modified LogNormal log-link logpdf/ReverseDiff (tape)                                            |  0.469 k allocs: 17.8 kB  |
| Modified clamped additive LogNormal base and effect logpdf/Enzyme forward                        |  0.091 k allocs: 3.05 kB  |
| Modified clamped additive LogNormal base and effect logpdf/Enzyme reverse                        | 0.068 k allocs: 0.0855 MB |
| Modified clamped additive LogNormal base and effect logpdf/ForwardDiff                           |  0.037 k allocs: 1.25 kB  |
| Modified clamped additive LogNormal base and effect logpdf/Mooncake forward                      | 1.16 k allocs: 0.0488 MB  |
| Modified clamped additive LogNormal base and effect logpdf/Mooncake reverse                      |  4.34 k allocs: 0.953 MB  |
| Modified clamped additive LogNormal base and effect logpdf/ReverseDiff (tape)                    |  1.22 k allocs: 0.046 MB  |
| Modified discrete logit-link per-bin logpdf/Enzyme forward                                       |  0.285 k allocs: 13.2 kB  |
| Modified discrete logit-link per-bin logpdf/Enzyme reverse                                       |  0.112 k allocs: 9.47 kB  |
| Modified discrete logit-link per-bin logpdf/ForwardDiff                                          |  0.062 k allocs: 5.36 kB  |
| Modified discrete logit-link per-bin logpdf/Mooncake forward                                     | 0.896 k allocs: 0.0399 MB |
| Modified discrete logit-link per-bin logpdf/Mooncake reverse                                     |  1.2 k allocs: 0.104 MB   |
| Modified discrete logit-link per-bin logpdf/ReverseDiff (tape)                                   | 1.04 k allocs: 0.0419 MB  |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Enzyme forward     |  0.421 k allocs: 10.6 kB  |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Enzyme reverse     |  0.477 k allocs: 14.3 kB  |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/ForwardDiff        |  0.162 k allocs: 5.52 kB  |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Mooncake forward   | 2.14 k allocs: 0.0882 MB  |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Mooncake reverse   |  5.37 k allocs: 0.24 MB   |
| Modified numeric quadrature clamped additive LogNormal base and effect logpdf/ReverseDiff (tape) |  10.6 k allocs: 0.394 MB  |
| Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme forward                     |  0.318 k allocs: 7.75 kB  |
| Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme reverse                     |  0.444 k allocs: 14.6 kB  |
| Modified numeric quadrature clamped additive LogNormal logpdf/ForwardDiff                        |  0.18 k allocs: 5.14 kB   |
| Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake forward                   | 1.27 k allocs: 0.0547 MB  |
| Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake reverse                   |   4.52 k allocs: 0.2 MB   |
| Modified numeric quadrature clamped additive LogNormal logpdf/ReverseDiff (tape)                 | 1.97 k allocs: 0.0729 MB  |
| Modified numeric quadrature clamped additive LogNormal query logccdf/Enzyme forward              |  0.109 k allocs: 2.73 kB  |
| Modified numeric quadrature clamped additive LogNormal query logccdf/Enzyme reverse              |  0.143 k allocs: 3.83 kB  |
| Modified numeric quadrature clamped additive LogNormal query logccdf/ForwardDiff                 |  0.059 k allocs: 1.72 kB  |
| Modified numeric quadrature clamped additive LogNormal query logccdf/Mooncake forward            |  0.45 k allocs: 20.2 kB   |
| Modified numeric quadrature clamped additive LogNormal query logccdf/Mooncake reverse            | 1.51 k allocs: 0.0651 MB  |
| Modified numeric quadrature clamped additive LogNormal query logccdf/ReverseDiff (tape)          |  0.093 k allocs: 2.91 kB  |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Enzyme forward          |  0.105 k allocs: 2.61 kB  |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Enzyme reverse          |  0.143 k allocs: 3.77 kB  |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/ForwardDiff             |  0.057 k allocs: 1.75 kB  |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Mooncake forward        |  0.465 k allocs: 22.3 kB  |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Mooncake reverse        |  1.22 k allocs: 0.048 MB  |
| Modified numeric quadrature clamped additive Uniform lower-bound logccdf/ReverseDiff (tape)      | 1.98 k allocs: 0.0712 MB  |
| Product{Weighted} LogNormal vector logpdf/Enzyme forward                                         |  0.042 k allocs: 1.89 kB  |
| Product{Weighted} LogNormal vector logpdf/Enzyme reverse                                         |   14  allocs: 0.859 kB    |
| Product{Weighted} LogNormal vector logpdf/ForwardDiff                                            |    15  allocs: 1.06 kB    |
| Product{Weighted} LogNormal vector logpdf/Mooncake forward                                       |  0.156 k allocs: 8.31 kB  |
| Product{Weighted} LogNormal vector logpdf/Mooncake reverse                                       |  0.371 k allocs: 23.2 kB  |
| Product{Weighted} LogNormal vector logpdf/ReverseDiff (tape)                                     |  0.261 k allocs: 10.7 kB  |
| Transformed cumulative LogNormal logpdf/Enzyme forward                                           |   20  allocs: 0.641 kB    |
| Transformed cumulative LogNormal logpdf/Enzyme reverse                                           |   2  allocs: 0.0781 kB    |
| Transformed cumulative LogNormal logpdf/ForwardDiff                                              |    7  allocs: 0.266 kB    |
| Transformed cumulative LogNormal logpdf/Mooncake forward                                         |  0.083 k allocs: 4.36 kB  |
| Transformed cumulative LogNormal logpdf/Mooncake reverse                                         |   0.26 k allocs: 25 kB    |
| Transformed cumulative LogNormal logpdf/ReverseDiff (tape)                                       |  0.263 k allocs: 10.6 kB  |
| Transformed series_transform LogNormal logpdf/Enzyme forward                                     |   20  allocs: 0.641 kB    |
| Transformed series_transform LogNormal logpdf/Enzyme reverse                                     |   2  allocs: 0.0781 kB    |
| Transformed series_transform LogNormal logpdf/ForwardDiff                                        |    7  allocs: 0.266 kB    |
| Transformed series_transform LogNormal logpdf/Mooncake forward                                   |  0.083 k allocs: 4.36 kB  |
| Transformed series_transform LogNormal logpdf/Mooncake reverse                                   |   0.26 k allocs: 25 kB    |
| Transformed series_transform LogNormal logpdf/ReverseDiff (tape)                                 |  0.263 k allocs: 10.6 kB  |
| Transformed thin LogNormal logpdf/Enzyme forward                                                 |   20  allocs: 0.641 kB    |
| Transformed thin LogNormal logpdf/Enzyme reverse                                                 |   2  allocs: 0.0781 kB    |
| Transformed thin LogNormal logpdf/ForwardDiff                                                    |    7  allocs: 0.266 kB    |
| Transformed thin LogNormal logpdf/Mooncake forward                                               |  0.083 k allocs: 4.36 kB  |
| Transformed thin LogNormal logpdf/Mooncake reverse                                               |   0.26 k allocs: 25 kB    |
| Transformed thin LogNormal logpdf/ReverseDiff (tape)                                             |  0.263 k allocs: 10.6 kB  |
| Weighted Affine LogNormal nested logpdf/Enzyme forward                                           |    28  allocs: 1.03 kB    |
| Weighted Affine LogNormal nested logpdf/Enzyme reverse                                           |   2  allocs: 0.0938 kB    |
| Weighted Affine LogNormal nested logpdf/ForwardDiff                                              |    7  allocs: 0.516 kB    |
| Weighted Affine LogNormal nested logpdf/Mooncake forward                                         |  0.125 k allocs: 6.53 kB  |
| Weighted Affine LogNormal nested logpdf/Mooncake reverse                                         |  0.307 k allocs: 14.6 kB  |
| Weighted Affine LogNormal nested logpdf/ReverseDiff (tape)                                       |  0.333 k allocs: 13.3 kB  |
| Weighted LogNormal observation-time weight logpdf/Enzyme forward                                 |   24  allocs: 0.719 kB    |
| Weighted LogNormal observation-time weight logpdf/Enzyme reverse                                 |   2  allocs: 0.0781 kB    |
| Weighted LogNormal observation-time weight logpdf/ForwardDiff                                    |    7  allocs: 0.297 kB    |
| Weighted LogNormal observation-time weight logpdf/Mooncake forward                               |  0.093 k allocs: 5.05 kB  |
| Weighted LogNormal observation-time weight logpdf/Mooncake reverse                               | 0.307 k allocs: 0.0348 MB |
| Weighted LogNormal observation-time weight logpdf/ReverseDiff (tape)                             |  0.294 k allocs: 11.7 kB  |
| Weighted LogNormal scalar logpdf/Enzyme forward                                                  |   24  allocs: 0.719 kB    |
| Weighted LogNormal scalar logpdf/Enzyme reverse                                                  |   2  allocs: 0.0781 kB    |
| Weighted LogNormal scalar logpdf/ForwardDiff                                                     |    7  allocs: 0.297 kB    |
| Weighted LogNormal scalar logpdf/Mooncake forward                                                |  0.097 k allocs: 5.39 kB  |
| Weighted LogNormal scalar logpdf/Mooncake reverse                                                | 0.335 k allocs: 0.0447 MB |
| Weighted LogNormal scalar logpdf/ReverseDiff (tape)                                              |  0.294 k allocs: 11.7 kB  |
| Weighted Sequential observed-total logpdf/Enzyme forward                                         |  0.662 k allocs: 25.7 kB  |
| Weighted Sequential observed-total logpdf/Enzyme reverse                                         | 1.63 k allocs: 0.0743 MB  |
| Weighted Sequential observed-total logpdf/ForwardDiff                                            |  0.198 k allocs: 10.1 kB  |
| Weighted Sequential observed-total logpdf/ReverseDiff (tape)                                     | 0.0386 M allocs: 1.52 MB  |

## Affine

### Time

| Benchmark              | ccd2119cbd4b54... |
|:---------------------- |:-----------------:|
| LogNormal/ccdf         |  2.73 ± 0.02 μs   |
| LogNormal/cdf          |  2.76 ± 0.02 μs   |
| LogNormal/construction |    21 ± 10 ns     |
| LogNormal/logpdf       |  2.2 ± 0.011 μs   |
| LogNormal/pdf          |  2.83 ± 0.011 μs  |
| LogNormal/quantile     |  0.32 ± 0.001 μs  |
| LogNormal/rand         |  0.691 ± 0.06 μs  |

### Memory

| Benchmark              |  ccd2119cbd4b54...  |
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

| Benchmark              | ccd2119cbd4b54... |
|:---------------------- |:-----------------:|
| LogNormal/ccdf         |  3.65 ± 0.12 μs   |
| LogNormal/cdf          |  3.73 ± 0.23 μs   |
| LogNormal/construction |     22 ± 0 ns     |
| LogNormal/logpdf       |  1.39 ± 0.045 μs  |
| LogNormal/pdf          |  1.68 ± 0.11 μs   |
| LogNormal/quantile     | 0.321 ± 0.003 μs  |
| LogNormal/rand         |  0.653 ± 0.09 μs  |

### Memory

| Benchmark              |  ccd2119cbd4b54...  |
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

| Benchmark                 |  ccd2119cbd4b54...  |
|:------------------------- |:-------------------:|
| IdentityLink/ccdf         |   4.75 ± 0.02 μs    |
| IdentityLink/cdf          |   5.03 ± 0.021 μs   |
| IdentityLink/construction |     20 ± 10 ns      |
| IdentityLink/logpdf       |   8.26 ± 0.04 μs    |
| IdentityLink/pdf          |   9.07 ± 0.04 μs    |
| IdentityLink/quantile     | 0.0957 ± 0.00011 ms |
| IdentityLink/rand         |  0.485 ± 0.014 ms   |
| LogLink/ccdf              |   4.95 ± 0.031 μs   |
| LogLink/cdf               |   5.41 ± 0.05 μs    |
| LogLink/construction      |     21 ± 10 ns      |
| LogLink/logpdf            |   6.5 ± 0.029 μs    |
| LogLink/pdf               |   7.51 ± 0.06 μs    |
| LogLink/quantile          |    0.641 ± 0 μs     |
| LogLink/rand              |   4.09 ± 0.21 μs    |

### Memory

| Benchmark                 |  ccd2119cbd4b54...  |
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

| Benchmark               | ccd2119cbd4b54... |
|:----------------------- |:-----------------:|
| cumulative/cdf          |   2.1 ± 0.02 μs   |
| cumulative/construction |    20 ± 10 ns     |
| cumulative/logpdf       |  1.28 ± 0.02 μs   |
| cumulative/rand         |  0.541 ± 0.08 μs  |
| thin/cdf                |  2.08 ± 0.01 μs   |
| thin/construction       |    21 ± 10 ns     |
| thin/logpdf             |  1.27 ± 0.01 μs   |
| thin/rand               |  0.541 ± 0.08 μs  |

### Memory

| Benchmark               |  ccd2119cbd4b54...  |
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

| Benchmark            | ccd2119cbd4b54... |
|:-------------------- |:-----------------:|
| Product/construction |  0.43 ± 0.16 μs   |
| Product/logpdf       |  2.16 ± 0.11 μs   |
| scalar/construction  |     30 ± 0 ns     |
| scalar/logpdf        |  1.87 ± 0.01 μs   |

### Memory

| Benchmark            |  ccd2119cbd4b54...  |
|:-------------------- |:-------------------:|
| Product/construction | 3  allocs: 2.45 kB  |
| Product/logpdf       | 6  allocs: 2.72 kB  |
| scalar/construction  |   0  allocs: 0 B    |
| scalar/logpdf        | 2  allocs: 0.906 kB |

## time_to_load

### Time

| Benchmark    | ccd2119cbd4b54... |
|:------------ |:-----------------:|
| time_to_load | 0.404 ± 0.0028 s  |

### Memory

| Benchmark    |   ccd2119cbd4b54...   |
|:------------ |:---------------------:|
| time_to_load | 0.2 k allocs: 11.8 kB |

## Per-benchmark timelines

&lt;details&gt; &lt;summary&gt;Show 8 plots&lt;/summary&gt;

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
