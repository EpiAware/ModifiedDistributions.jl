|                                                                                                               | ccd2119cbd4b54...   |
|:--------------------------------------------------------------------------------------------------------------|:-------------------:|
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme forward                                               | 3.83 ± 0.099 μs     |
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme reverse                                               | 0.241 ± 0.01 μs     |
| AD gradients/Affine LogNormal scale+shift logpdf/ForwardDiff                                                  | 0.521 ± 0.01 μs     |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake forward                                             | 11.2 ± 0.83 μs      |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake reverse                                             | 12.7 ± 0.92 μs      |
| AD gradients/Affine LogNormal scale+shift logpdf/ReverseDiff (tape)                                           | 13.3 ± 1.2 μs       |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/Enzyme forward                                            | 0.0397 ± 0.00086 ms |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/Enzyme reverse                                            | 0.0426 ± 0.0022 ms  |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/ForwardDiff                                               | 30.9 ± 0.76 μs      |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/Mooncake forward                                          | 0.158 ± 0.0096 ms   |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/Mooncake reverse                                          | 0.146 ± 0.018 ms    |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/ReverseDiff (tape)                                        | 0.327 ± 0.043 ms    |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme forward                                           | 4.12 ± 0.09 μs      |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme reverse                                           | 1.18 ± 0.16 μs      |
| AD gradients/Modified LogNormal identity-link logpdf/ForwardDiff                                              | 0.822 ± 0.01 μs     |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake forward                                         | 15.5 ± 0.69 μs      |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake reverse                                         | 31.1 ± 4.8 μs       |
| AD gradients/Modified LogNormal identity-link logpdf/ReverseDiff (tape)                                       | 26.5 ± 0.84 μs      |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme forward                                                | 4 ± 0.08 μs         |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme reverse                                                | 0.591 ± 0.01 μs     |
| AD gradients/Modified LogNormal log-link logpdf/ForwardDiff                                                   | 0.681 ± 0.01 μs     |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake forward                                              | 14.7 ± 0.61 μs      |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake reverse                                              | 30.3 ± 4.4 μs       |
| AD gradients/Modified LogNormal log-link logpdf/ReverseDiff (tape)                                            | 21.6 ± 0.72 μs      |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/Enzyme forward                        | 0.0954 ± 0.00056 ms |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/Enzyme reverse                        | 0.109 ± 0.0083 ms   |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/ForwardDiff                           | 0.079 ± 0.00028 ms  |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/Mooncake forward                      | 0.805 ± 0.009 ms    |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/Mooncake reverse                      | 0.937 ± 0.036 ms    |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/ReverseDiff (tape)                    | 0.133 ± 0.0081 ms   |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme forward                                       | 8.06 ± 1 μs         |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme reverse                                       | 8.26 ± 0.84 μs      |
| AD gradients/Modified discrete logit-link per-bin logpdf/ForwardDiff                                          | 1.68 ± 0.25 μs      |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake forward                                     | 0.0499 ± 0.01 ms    |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake reverse                                     | 0.0898 ± 0.012 ms   |
| AD gradients/Modified discrete logit-link per-bin logpdf/ReverseDiff (tape)                                   | 0.0369 ± 0.0016 ms  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Enzyme forward     | 0.13 ± 0.0019 ms    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Enzyme reverse     | 0.156 ± 0.0017 ms   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/ForwardDiff        | 0.103 ± 0.00082 ms  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Mooncake forward   | 0.666 ± 0.02 ms     |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Mooncake reverse   | 0.532 ± 0.049 ms    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/ReverseDiff (tape) | 0.618 ± 0.094 ms    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme forward                     | 0.133 ± 0.001 ms    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme reverse                     | 0.162 ± 0.0019 ms   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ForwardDiff                        | 0.109 ± 0.00064 ms  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake forward                   | 0.425 ± 0.014 ms    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake reverse                   | 0.497 ± 0.045 ms    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ReverseDiff (tape)                 | 0.199 ± 0.02 ms     |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/Enzyme forward              | 0.0428 ± 0.00054 ms |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/Enzyme reverse              | 0.0491 ± 0.00078 ms |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/ForwardDiff                 | 0.0346 ± 0.00043 ms |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/Mooncake forward            | 0.137 ± 0.0024 ms   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/Mooncake reverse            | 0.156 ± 0.014 ms    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/ReverseDiff (tape)          | 0.0345 ± 0.00038 ms |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Enzyme forward          | 21 ± 0.29 μs        |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Enzyme reverse          | 26.2 ± 0.44 μs      |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/ForwardDiff             | 14.6 ± 0.2 μs       |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Mooncake forward        | 0.0697 ± 0.0015 ms  |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Mooncake reverse        | 0.0843 ± 0.0086 ms  |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/ReverseDiff (tape)      | 0.104 ± 0.017 ms    |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme forward                                         | 3.94 ± 0.25 μs      |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme reverse                                         | 0.817 ± 0.55 μs     |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ForwardDiff                                            | 0.457 ± 0.059 μs    |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake forward                                       | 10.9 ± 0.63 μs      |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake reverse                                       | 17.2 ± 1.4 μs       |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ReverseDiff (tape)                                     | 9.64 ± 0.48 μs      |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme forward                                           | 3.75 ± 0.07 μs      |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme reverse                                           | 0.191 ± 0.01 μs     |
| AD gradients/Transformed cumulative LogNormal logpdf/ForwardDiff                                              | 0.44 ± 0.01 μs      |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake forward                                         | 7.84 ± 1.3 μs       |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake reverse                                         | 17.7 ± 4 μs         |
| AD gradients/Transformed cumulative LogNormal logpdf/ReverseDiff (tape)                                       | 11.6 ± 0.42 μs      |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme forward                                     | 3.76 ± 0.08 μs      |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme reverse                                     | 0.191 ± 0.01 μs     |
| AD gradients/Transformed series_transform LogNormal logpdf/ForwardDiff                                        | 0.431 ± 0.01 μs     |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake forward                                   | 7.56 ± 0.37 μs      |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake reverse                                   | 17.7 ± 4 μs         |
| AD gradients/Transformed series_transform LogNormal logpdf/ReverseDiff (tape)                                 | 11.5 ± 0.39 μs      |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme forward                                                 | 3.77 ± 0.071 μs     |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme reverse                                                 | 0.191 ± 0.01 μs     |
| AD gradients/Transformed thin LogNormal logpdf/ForwardDiff                                                    | 0.45 ± 0.01 μs      |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake forward                                               | 7.67 ± 0.45 μs      |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake reverse                                               | 17.7 ± 4.3 μs       |
| AD gradients/Transformed thin LogNormal logpdf/ReverseDiff (tape)                                             | 11.7 ± 0.63 μs      |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme forward                                           | 6.09 ± 0.08 μs      |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme reverse                                           | 0.37 ± 0.01 μs      |
| AD gradients/Weighted Affine LogNormal nested logpdf/ForwardDiff                                              | 0.671 ± 0.021 μs    |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake forward                                         | 15.2 ± 0.53 μs      |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake reverse                                         | 17.4 ± 0.83 μs      |
| AD gradients/Weighted Affine LogNormal nested logpdf/ReverseDiff (tape)                                       | 17.9 ± 0.4 μs       |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme forward                                 | 5.8 ± 0.07 μs       |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme reverse                                 | 0.451 ± 0 μs        |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ForwardDiff                                    | 0.561 ± 0 μs        |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake forward                               | 10.4 ± 0.45 μs      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake reverse                               | 28.5 ± 2.9 μs       |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ReverseDiff (tape)                             | 16.8 ± 0.81 μs      |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme forward                                                  | 5.8 ± 0.061 μs      |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme reverse                                                  | 0.451 ± 0.01 μs     |
| AD gradients/Weighted LogNormal scalar logpdf/ForwardDiff                                                     | 0.571 ± 0.02 μs     |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake forward                                                | 10.6 ± 0.41 μs      |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake reverse                                                | 0.0351 ± 0.0036 ms  |
| AD gradients/Weighted LogNormal scalar logpdf/ReverseDiff (tape)                                              | 16.7 ± 0.38 μs      |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme forward                                         | 0.118 ± 0.0028 ms   |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme reverse                                         | 0.29 ± 0.025 ms     |
| AD gradients/Weighted Sequential observed-total logpdf/ForwardDiff                                            | 0.0797 ± 0.001 ms   |
| AD gradients/Weighted Sequential observed-total logpdf/ReverseDiff (tape)                                     | 2.27 ± 0.083 ms     |
| Affine/LogNormal/ccdf                                                                                         | 2.73 ± 0.02 μs      |
| Affine/LogNormal/cdf                                                                                          | 2.76 ± 0.02 μs      |
| Affine/LogNormal/construction                                                                                 | 21 ± 10 ns          |
| Affine/LogNormal/logpdf                                                                                       | 2.2 ± 0.011 μs      |
| Affine/LogNormal/pdf                                                                                          | 2.83 ± 0.011 μs     |
| Affine/LogNormal/quantile                                                                                     | 0.32 ± 0.001 μs     |
| Affine/LogNormal/rand                                                                                         | 0.691 ± 0.06 μs     |
| Baseline/LogNormal/ccdf                                                                                       | 3.65 ± 0.12 μs      |
| Baseline/LogNormal/cdf                                                                                        | 3.73 ± 0.23 μs      |
| Baseline/LogNormal/construction                                                                               | 22 ± 0 ns           |
| Baseline/LogNormal/logpdf                                                                                     | 1.39 ± 0.045 μs     |
| Baseline/LogNormal/pdf                                                                                        | 1.68 ± 0.11 μs      |
| Baseline/LogNormal/quantile                                                                                   | 0.321 ± 0.003 μs    |
| Baseline/LogNormal/rand                                                                                       | 0.653 ± 0.09 μs     |
| Modified/IdentityLink/ccdf                                                                                    | 4.75 ± 0.02 μs      |
| Modified/IdentityLink/cdf                                                                                     | 5.03 ± 0.021 μs     |
| Modified/IdentityLink/construction                                                                            | 20 ± 10 ns          |
| Modified/IdentityLink/logpdf                                                                                  | 8.26 ± 0.04 μs      |
| Modified/IdentityLink/pdf                                                                                     | 9.07 ± 0.04 μs      |
| Modified/IdentityLink/quantile                                                                                | 0.0957 ± 0.00011 ms |
| Modified/IdentityLink/rand                                                                                    | 0.485 ± 0.014 ms    |
| Modified/LogLink/ccdf                                                                                         | 4.95 ± 0.031 μs     |
| Modified/LogLink/cdf                                                                                          | 5.41 ± 0.05 μs      |
| Modified/LogLink/construction                                                                                 | 21 ± 10 ns          |
| Modified/LogLink/logpdf                                                                                       | 6.5 ± 0.029 μs      |
| Modified/LogLink/pdf                                                                                          | 7.51 ± 0.06 μs      |
| Modified/LogLink/quantile                                                                                     | 0.641 ± 0 μs        |
| Modified/LogLink/rand                                                                                         | 4.09 ± 0.21 μs      |
| Transformed/cumulative/cdf                                                                                    | 2.1 ± 0.02 μs       |
| Transformed/cumulative/construction                                                                           | 20 ± 10 ns          |
| Transformed/cumulative/logpdf                                                                                 | 1.28 ± 0.02 μs      |
| Transformed/cumulative/rand                                                                                   | 0.541 ± 0.08 μs     |
| Transformed/thin/cdf                                                                                          | 2.08 ± 0.01 μs      |
| Transformed/thin/construction                                                                                 | 21 ± 10 ns          |
| Transformed/thin/logpdf                                                                                       | 1.27 ± 0.01 μs      |
| Transformed/thin/rand                                                                                         | 0.541 ± 0.08 μs     |
| Weighted/Product/construction                                                                                 | 0.43 ± 0.16 μs      |
| Weighted/Product/logpdf                                                                                       | 2.16 ± 0.11 μs      |
| Weighted/scalar/construction                                                                                  | 30 ± 0 ns           |
| Weighted/scalar/logpdf                                                                                        | 1.87 ± 0.01 μs      |
| time_to_load                                                                                                  | 0.404 ± 0.0028 s    |

|                                                                                                               | ccd2119cbd4b54...         |
|:--------------------------------------------------------------------------------------------------------------|:-------------------------:|
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme forward                                               | 24  allocs: 0.953 kB      |
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme reverse                                               | 2  allocs: 0.0938 kB      |
| AD gradients/Affine LogNormal scale+shift logpdf/ForwardDiff                                                  | 7  allocs: 0.484 kB       |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake forward                                             | 0.112 k allocs: 5.56 kB   |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake reverse                                             | 0.269 k allocs: 12.4 kB   |
| AD gradients/Affine LogNormal scale+shift logpdf/ReverseDiff (tape)                                           | 0.308 k allocs: 12.5 kB   |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/Enzyme forward                                            | 0.034 k allocs: 1.44 kB   |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/Enzyme reverse                                            | 13  allocs: 1.67 kB       |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/ForwardDiff                                               | 10  allocs: 0.531 kB      |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/Mooncake forward                                          | 0.18 k allocs: 8.5 kB     |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/Mooncake reverse                                          | 0.785 k allocs: 0.123 MB  |
| AD gradients/Convolved Modified Gamma+LogNormal cdf/ReverseDiff (tape)                                        | 7.77 k allocs: 0.296 MB   |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme forward                                           | 22  allocs: 0.75 kB       |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme reverse                                           | 8  allocs: 1.38 kB        |
| AD gradients/Modified LogNormal identity-link logpdf/ForwardDiff                                              | 7  allocs: 0.359 kB       |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake forward                                         | 0.122 k allocs: 6.25 kB   |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake reverse                                         | 0.453 k allocs: 0.0402 MB |
| AD gradients/Modified LogNormal identity-link logpdf/ReverseDiff (tape)                                       | 0.585 k allocs: 21.6 kB   |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme forward                                                | 22  allocs: 0.75 kB       |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme reverse                                                | 2  allocs: 0.0781 kB      |
| AD gradients/Modified LogNormal log-link logpdf/ForwardDiff                                                   | 7  allocs: 0.359 kB       |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake forward                                              | 0.116 k allocs: 5.73 kB   |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake reverse                                              | 0.407 k allocs: 0.0376 MB |
| AD gradients/Modified LogNormal log-link logpdf/ReverseDiff (tape)                                            | 0.469 k allocs: 17.8 kB   |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/Enzyme forward                        | 0.091 k allocs: 3.05 kB   |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/Enzyme reverse                        | 0.068 k allocs: 0.0855 MB |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/ForwardDiff                           | 0.037 k allocs: 1.25 kB   |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/Mooncake forward                      | 1.16 k allocs: 0.0488 MB  |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/Mooncake reverse                      | 4.34 k allocs: 0.953 MB   |
| AD gradients/Modified clamped additive LogNormal base and effect logpdf/ReverseDiff (tape)                    | 1.22 k allocs: 0.046 MB   |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme forward                                       | 0.285 k allocs: 13.2 kB   |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme reverse                                       | 0.112 k allocs: 9.47 kB   |
| AD gradients/Modified discrete logit-link per-bin logpdf/ForwardDiff                                          | 0.062 k allocs: 5.36 kB   |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake forward                                     | 0.896 k allocs: 0.0399 MB |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake reverse                                     | 1.2 k allocs: 0.104 MB    |
| AD gradients/Modified discrete logit-link per-bin logpdf/ReverseDiff (tape)                                   | 1.04 k allocs: 0.0419 MB  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Enzyme forward     | 0.421 k allocs: 10.6 kB   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Enzyme reverse     | 0.477 k allocs: 14.3 kB   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/ForwardDiff        | 0.162 k allocs: 5.52 kB   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Mooncake forward   | 2.14 k allocs: 0.0882 MB  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/Mooncake reverse   | 5.37 k allocs: 0.24 MB    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal base and effect logpdf/ReverseDiff (tape) | 10.6 k allocs: 0.394 MB   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme forward                     | 0.318 k allocs: 7.75 kB   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme reverse                     | 0.444 k allocs: 14.6 kB   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ForwardDiff                        | 0.18 k allocs: 5.14 kB    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake forward                   | 1.27 k allocs: 0.0547 MB  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake reverse                   | 4.52 k allocs: 0.2 MB     |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ReverseDiff (tape)                 | 1.97 k allocs: 0.0729 MB  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/Enzyme forward              | 0.109 k allocs: 2.73 kB   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/Enzyme reverse              | 0.143 k allocs: 3.83 kB   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/ForwardDiff                 | 0.059 k allocs: 1.72 kB   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/Mooncake forward            | 0.45 k allocs: 20.2 kB    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/Mooncake reverse            | 1.51 k allocs: 0.0651 MB  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal query logccdf/ReverseDiff (tape)          | 0.093 k allocs: 2.91 kB   |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Enzyme forward          | 0.105 k allocs: 2.61 kB   |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Enzyme reverse          | 0.143 k allocs: 3.77 kB   |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/ForwardDiff             | 0.057 k allocs: 1.75 kB   |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Mooncake forward        | 0.465 k allocs: 22.3 kB   |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/Mooncake reverse        | 1.22 k allocs: 0.048 MB   |
| AD gradients/Modified numeric quadrature clamped additive Uniform lower-bound logccdf/ReverseDiff (tape)      | 1.98 k allocs: 0.0712 MB  |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme forward                                         | 0.042 k allocs: 1.89 kB   |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme reverse                                         | 14  allocs: 0.859 kB      |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ForwardDiff                                            | 15  allocs: 1.06 kB       |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake forward                                       | 0.156 k allocs: 8.31 kB   |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake reverse                                       | 0.371 k allocs: 23.2 kB   |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ReverseDiff (tape)                                     | 0.261 k allocs: 10.7 kB   |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme forward                                           | 20  allocs: 0.641 kB      |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme reverse                                           | 2  allocs: 0.0781 kB      |
| AD gradients/Transformed cumulative LogNormal logpdf/ForwardDiff                                              | 7  allocs: 0.266 kB       |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake forward                                         | 0.083 k allocs: 4.36 kB   |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake reverse                                         | 0.26 k allocs: 25 kB      |
| AD gradients/Transformed cumulative LogNormal logpdf/ReverseDiff (tape)                                       | 0.263 k allocs: 10.6 kB   |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme forward                                     | 20  allocs: 0.641 kB      |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme reverse                                     | 2  allocs: 0.0781 kB      |
| AD gradients/Transformed series_transform LogNormal logpdf/ForwardDiff                                        | 7  allocs: 0.266 kB       |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake forward                                   | 0.083 k allocs: 4.36 kB   |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake reverse                                   | 0.26 k allocs: 25 kB      |
| AD gradients/Transformed series_transform LogNormal logpdf/ReverseDiff (tape)                                 | 0.263 k allocs: 10.6 kB   |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme forward                                                 | 20  allocs: 0.641 kB      |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme reverse                                                 | 2  allocs: 0.0781 kB      |
| AD gradients/Transformed thin LogNormal logpdf/ForwardDiff                                                    | 7  allocs: 0.266 kB       |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake forward                                               | 0.083 k allocs: 4.36 kB   |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake reverse                                               | 0.26 k allocs: 25 kB      |
| AD gradients/Transformed thin LogNormal logpdf/ReverseDiff (tape)                                             | 0.263 k allocs: 10.6 kB   |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme forward                                           | 28  allocs: 1.03 kB       |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme reverse                                           | 2  allocs: 0.0938 kB      |
| AD gradients/Weighted Affine LogNormal nested logpdf/ForwardDiff                                              | 7  allocs: 0.516 kB       |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake forward                                         | 0.125 k allocs: 6.53 kB   |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake reverse                                         | 0.307 k allocs: 14.6 kB   |
| AD gradients/Weighted Affine LogNormal nested logpdf/ReverseDiff (tape)                                       | 0.333 k allocs: 13.3 kB   |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme forward                                 | 24  allocs: 0.719 kB      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme reverse                                 | 2  allocs: 0.0781 kB      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ForwardDiff                                    | 7  allocs: 0.297 kB       |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake forward                               | 0.093 k allocs: 5.05 kB   |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake reverse                               | 0.307 k allocs: 0.0348 MB |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ReverseDiff (tape)                             | 0.294 k allocs: 11.7 kB   |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme forward                                                  | 24  allocs: 0.719 kB      |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme reverse                                                  | 2  allocs: 0.0781 kB      |
| AD gradients/Weighted LogNormal scalar logpdf/ForwardDiff                                                     | 7  allocs: 0.297 kB       |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake forward                                                | 0.097 k allocs: 5.39 kB   |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake reverse                                                | 0.335 k allocs: 0.0447 MB |
| AD gradients/Weighted LogNormal scalar logpdf/ReverseDiff (tape)                                              | 0.294 k allocs: 11.7 kB   |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme forward                                         | 0.662 k allocs: 25.7 kB   |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme reverse                                         | 1.63 k allocs: 0.0743 MB  |
| AD gradients/Weighted Sequential observed-total logpdf/ForwardDiff                                            | 0.198 k allocs: 10.1 kB   |
| AD gradients/Weighted Sequential observed-total logpdf/ReverseDiff (tape)                                     | 0.0386 M allocs: 1.52 MB  |
| Affine/LogNormal/ccdf                                                                                         | 2  allocs: 0.906 kB       |
| Affine/LogNormal/cdf                                                                                          | 2  allocs: 0.906 kB       |
| Affine/LogNormal/construction                                                                                 | 0  allocs: 0 B            |
| Affine/LogNormal/logpdf                                                                                       | 2  allocs: 0.906 kB       |
| Affine/LogNormal/pdf                                                                                          | 2  allocs: 0.906 kB       |
| Affine/LogNormal/quantile                                                                                     | 2  allocs: 0.219 kB       |
| Affine/LogNormal/rand                                                                                         | 2  allocs: 0.906 kB       |
| Baseline/LogNormal/ccdf                                                                                       | 2  allocs: 0.906 kB       |
| Baseline/LogNormal/cdf                                                                                        | 2  allocs: 0.906 kB       |
| Baseline/LogNormal/construction                                                                               | 0  allocs: 0 B            |
| Baseline/LogNormal/logpdf                                                                                     | 2  allocs: 0.906 kB       |
| Baseline/LogNormal/pdf                                                                                        | 2  allocs: 0.906 kB       |
| Baseline/LogNormal/quantile                                                                                   | 2  allocs: 0.219 kB       |
| Baseline/LogNormal/rand                                                                                       | 2  allocs: 0.906 kB       |
| Modified/IdentityLink/ccdf                                                                                    | 2  allocs: 0.906 kB       |
| Modified/IdentityLink/cdf                                                                                     | 2  allocs: 0.906 kB       |
| Modified/IdentityLink/construction                                                                            | 0  allocs: 0 B            |
| Modified/IdentityLink/logpdf                                                                                  | 2  allocs: 0.906 kB       |
| Modified/IdentityLink/pdf                                                                                     | 2  allocs: 0.906 kB       |
| Modified/IdentityLink/quantile                                                                                | 2  allocs: 0.219 kB       |
| Modified/IdentityLink/rand                                                                                    | 2  allocs: 0.906 kB       |
| Modified/LogLink/ccdf                                                                                         | 2  allocs: 0.906 kB       |
| Modified/LogLink/cdf                                                                                          | 2  allocs: 0.906 kB       |
| Modified/LogLink/construction                                                                                 | 0  allocs: 0 B            |
| Modified/LogLink/logpdf                                                                                       | 2  allocs: 0.906 kB       |
| Modified/LogLink/pdf                                                                                          | 2  allocs: 0.906 kB       |
| Modified/LogLink/quantile                                                                                     | 2  allocs: 0.219 kB       |
| Modified/LogLink/rand                                                                                         | 2  allocs: 0.906 kB       |
| Transformed/cumulative/cdf                                                                                    | 2  allocs: 0.906 kB       |
| Transformed/cumulative/construction                                                                           | 0  allocs: 0 B            |
| Transformed/cumulative/logpdf                                                                                 | 2  allocs: 0.906 kB       |
| Transformed/cumulative/rand                                                                                   | 2  allocs: 0.906 kB       |
| Transformed/thin/cdf                                                                                          | 2  allocs: 0.906 kB       |
| Transformed/thin/construction                                                                                 | 0  allocs: 0 B            |
| Transformed/thin/logpdf                                                                                       | 2  allocs: 0.906 kB       |
| Transformed/thin/rand                                                                                         | 2  allocs: 0.906 kB       |
| Weighted/Product/construction                                                                                 | 3  allocs: 2.45 kB        |
| Weighted/Product/logpdf                                                                                       | 6  allocs: 2.72 kB        |
| Weighted/scalar/construction                                                                                  | 0  allocs: 0 B            |
| Weighted/scalar/logpdf                                                                                        | 2  allocs: 0.906 kB       |
| time_to_load                                                                                                  | 0.2 k allocs: 11.8 kB     |

