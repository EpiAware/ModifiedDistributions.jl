|                                                                                               | 887b89c1cf5061...   |
|:----------------------------------------------------------------------------------------------|:-------------------:|
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme forward                               | 3.88 ± 0.12 μs      |
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme reverse                               | 0.249 ± 0.024 μs    |
| AD gradients/Affine LogNormal scale+shift logpdf/ForwardDiff                                  | 0.683 ± 0.051 μs    |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake forward                             | 11.5 ± 0.65 μs      |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake reverse                             | 12.8 ± 0.99 μs      |
| AD gradients/Affine LogNormal scale+shift logpdf/ReverseDiff (tape)                           | 13.2 ± 0.7 μs       |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme forward                           | 4.11 ± 0.074 μs     |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme reverse                           | 1.58 ± 0.47 μs      |
| AD gradients/Modified LogNormal identity-link logpdf/ForwardDiff                              | 0.861 ± 0.1 μs      |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake forward                         | 16 ± 0.75 μs        |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake reverse                         | 31.5 ± 3.9 μs       |
| AD gradients/Modified LogNormal identity-link logpdf/ReverseDiff (tape)                       | 26.1 ± 0.93 μs      |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme forward                                | 4 ± 0.079 μs        |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme reverse                                | 0.569 ± 0.0048 μs   |
| AD gradients/Modified LogNormal log-link logpdf/ForwardDiff                                   | 0.785 ± 0.028 μs    |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake forward                              | 15.1 ± 0.63 μs      |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake reverse                              | 29.8 ± 3.7 μs       |
| AD gradients/Modified LogNormal log-link logpdf/ReverseDiff (tape)                            | 21.5 ± 0.79 μs      |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme forward                       | 11.5 ± 2.9 μs       |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme reverse                       | 14.7 ± 3.4 μs       |
| AD gradients/Modified discrete logit-link per-bin logpdf/ForwardDiff                          | 3.44 ± 0.58 μs      |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake forward                     | 0.0504 ± 0.011 ms   |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake reverse                     | 0.0892 ± 0.01 ms    |
| AD gradients/Modified discrete logit-link per-bin logpdf/ReverseDiff (tape)                   | 0.0367 ± 0.0033 ms  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme forward     | 0.132 ± 0.0012 ms   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ForwardDiff        | 0.103 ± 0.00055 ms  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake forward   | 0.586 ± 0.018 ms    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ReverseDiff (tape) | 0.543 ± 0.086 ms    |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme forward                         | 4.69 ± 0.35 μs      |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme reverse                         | 1.05 ± 0.25 μs      |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ForwardDiff                            | 0.799 ± 0.052 μs    |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake forward                       | 12.9 ± 0.72 μs      |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake reverse                       | 20 ± 1.4 μs         |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ReverseDiff (tape)                     | 11.4 ± 0.66 μs      |
| AD gradients/Thinned convolved series sum/Enzyme forward                                      | 6.49 ± 0.15 μs      |
| AD gradients/Thinned convolved series sum/Enzyme reverse                                      | 2.89 ± 0.07 μs      |
| AD gradients/Thinned convolved series sum/ForwardDiff                                         | 2.75 ± 0.063 μs     |
| AD gradients/Thinned convolved series sum/Mooncake forward                                    | 16 ± 0.83 μs        |
| AD gradients/Thinned convolved series sum/Mooncake reverse                                    | 21.1 ± 2 μs         |
| AD gradients/Thinned convolved series sum/ReverseDiff (tape)                                  | 25 ± 0.83 μs        |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme forward                           | 3.7 ± 0.061 μs      |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme reverse                           | 0.189 ± 0.019 μs    |
| AD gradients/Transformed cumulative LogNormal logpdf/ForwardDiff                              | 0.474 ± 0.085 μs    |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake forward                         | 7.87 ± 0.36 μs      |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake reverse                         | 18.4 ± 4.2 μs       |
| AD gradients/Transformed cumulative LogNormal logpdf/ReverseDiff (tape)                       | 11.9 ± 0.59 μs      |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme forward                     | 3.69 ± 0.068 μs     |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme reverse                     | 0.188 ± 0.018 μs    |
| AD gradients/Transformed series_transform LogNormal logpdf/ForwardDiff                        | 0.457 ± 0.082 μs    |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake forward                   | 7.84 ± 0.32 μs      |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake reverse                   | 18 ± 3.2 μs         |
| AD gradients/Transformed series_transform LogNormal logpdf/ReverseDiff (tape)                 | 11.8 ± 0.58 μs      |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme forward                                 | 3.68 ± 0.063 μs     |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme reverse                                 | 0.189 ± 0.019 μs    |
| AD gradients/Transformed thin LogNormal logpdf/ForwardDiff                                    | 0.475 ± 0.082 μs    |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake forward                               | 7.7 ± 0.3 μs        |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake reverse                               | 17.8 ± 3 μs         |
| AD gradients/Transformed thin LogNormal logpdf/ReverseDiff (tape)                             | 11.8 ± 0.51 μs      |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme forward                           | 4.5 ± 0.092 μs      |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme reverse                           | 0.283 ± 0.025 μs    |
| AD gradients/Weighted Affine LogNormal nested logpdf/ForwardDiff                              | 0.719 ± 0.071 μs    |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake forward                         | 11.9 ± 0.62 μs      |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake reverse                         | 14.4 ± 1 μs         |
| AD gradients/Weighted Affine LogNormal nested logpdf/ReverseDiff (tape)                       | 14.5 ± 0.66 μs      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme forward                 | 4.31 ± 0.074 μs     |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme reverse                 | 0.326 ± 0.0024 μs   |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ForwardDiff                    | 0.504 ± 0.074 μs    |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake forward               | 8.38 ± 0.39 μs      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake reverse               | 23 ± 2.8 μs         |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ReverseDiff (tape)             | 13.9 ± 0.69 μs      |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme forward                                  | 4.29 ± 0.077 μs     |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme reverse                                  | 0.328 ± 0.0031 μs   |
| AD gradients/Weighted LogNormal scalar logpdf/ForwardDiff                                     | 0.506 ± 0.074 μs    |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake forward                                | 8.44 ± 0.41 μs      |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake reverse                                | 29.4 ± 3.2 μs       |
| AD gradients/Weighted LogNormal scalar logpdf/ReverseDiff (tape)                              | 13.5 ± 0.64 μs      |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme forward                         | 0.092 ± 0.0028 ms   |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme reverse                         | 0.228 ± 0.014 ms    |
| AD gradients/Weighted Sequential observed-total logpdf/ForwardDiff                            | 0.0631 ± 0.0013 ms  |
| AD gradients/Weighted Sequential observed-total logpdf/ReverseDiff (tape)                     | 1.9 ± 0.32 ms       |
| Affine/LogNormal/ccdf                                                                         | 2.74 ± 0.35 μs      |
| Affine/LogNormal/cdf                                                                          | 2.76 ± 0.35 μs      |
| Affine/LogNormal/construction                                                                 | 3.5 ± 0.8 ns        |
| Affine/LogNormal/logpdf                                                                       | 2.2 ± 0.32 μs       |
| Affine/LogNormal/pdf                                                                          | 2.83 ± 0.32 μs      |
| Affine/LogNormal/quantile                                                                     | 0.368 ± 0.013 μs    |
| Affine/LogNormal/rand                                                                         | 1.02 ± 0.037 μs     |
| Baseline/LogNormal/ccdf                                                                       | 2.07 ± 0.35 μs      |
| Baseline/LogNormal/cdf                                                                        | 2.05 ± 0.35 μs      |
| Baseline/LogNormal/construction                                                               | 1.35 ± 0 ns         |
| Baseline/LogNormal/logpdf                                                                     | 1.33 ± 0.31 μs      |
| Baseline/LogNormal/pdf                                                                        | 1.85 ± 0.3 μs       |
| Baseline/LogNormal/quantile                                                                   | 0.351 ± 0.011 μs    |
| Baseline/LogNormal/rand                                                                       | 0.888 ± 0.041 μs    |
| Modified/IdentityLink/ccdf                                                                    | 4.78 ± 0.55 μs      |
| Modified/IdentityLink/cdf                                                                     | 5.01 ± 0.05 μs      |
| Modified/IdentityLink/construction                                                            | 2.7 ± 0.01 ns       |
| Modified/IdentityLink/logpdf                                                                  | 8.24 ± 0.043 μs     |
| Modified/IdentityLink/pdf                                                                     | 9.08 ± 0.28 μs      |
| Modified/IdentityLink/quantile                                                                | 0.0957 ± 0.00012 ms |
| Modified/IdentityLink/rand                                                                    | 0.486 ± 0.013 ms    |
| Modified/LogLink/ccdf                                                                         | 4.94 ± 0.15 μs      |
| Modified/LogLink/cdf                                                                          | 5.38 ± 0.052 μs     |
| Modified/LogLink/construction                                                                 | 2.44 ± 0.01 ns      |
| Modified/LogLink/logpdf                                                                       | 6.48 ± 0.026 μs     |
| Modified/LogLink/pdf                                                                          | 7.5 ± 0.038 μs      |
| Modified/LogLink/quantile                                                                     | 0.689 ± 0.018 μs    |
| Modified/LogLink/rand                                                                         | 4.1 ± 0.34 μs       |
| Transformed/cumulative/cdf                                                                    | 2.06 ± 0.35 μs      |
| Transformed/cumulative/construction                                                           | 2.43 ± 0.009 ns     |
| Transformed/cumulative/logpdf                                                                 | 1.34 ± 0.3 μs       |
| Transformed/cumulative/rand                                                                   | 0.882 ± 0.039 μs    |
| Transformed/thin/cdf                                                                          | 2.08 ± 0.34 μs      |
| Transformed/thin/construction                                                                 | 2.7 ± 0.001 ns      |
| Transformed/thin/logpdf                                                                       | 1.34 ± 0.31 μs      |
| Transformed/thin/rand                                                                         | 0.879 ± 0.042 μs    |
| Weighted/Product/construction                                                                 | 0.203 ± 0.31 μs     |
| Weighted/Product/logpdf                                                                       | 2.51 ± 0.22 μs      |
| Weighted/scalar/construction                                                                  | 2.43 ± 0.01 ns      |
| Weighted/scalar/logpdf                                                                        | 1.32 ± 0.32 μs      |
| time_to_load                                                                                  | 0.468 ± 0.0052 s    |

|                                                                                               | 887b89c1cf5061...         |
|:----------------------------------------------------------------------------------------------|:-------------------------:|
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme forward                               | 24  allocs: 0.953 kB      |
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme reverse                               | 2  allocs: 0.0938 kB      |
| AD gradients/Affine LogNormal scale+shift logpdf/ForwardDiff                                  | 7  allocs: 0.484 kB       |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake forward                             | 0.112 k allocs: 5.56 kB   |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake reverse                             | 0.269 k allocs: 12.4 kB   |
| AD gradients/Affine LogNormal scale+shift logpdf/ReverseDiff (tape)                           | 0.308 k allocs: 12.5 kB   |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme forward                           | 22  allocs: 0.75 kB       |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme reverse                           | 8  allocs: 1.38 kB        |
| AD gradients/Modified LogNormal identity-link logpdf/ForwardDiff                              | 7  allocs: 0.359 kB       |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake forward                         | 0.122 k allocs: 6.25 kB   |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake reverse                         | 0.453 k allocs: 0.0402 MB |
| AD gradients/Modified LogNormal identity-link logpdf/ReverseDiff (tape)                       | 0.585 k allocs: 21.6 kB   |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme forward                                | 22  allocs: 0.75 kB       |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme reverse                                | 2  allocs: 0.0781 kB      |
| AD gradients/Modified LogNormal log-link logpdf/ForwardDiff                                   | 7  allocs: 0.359 kB       |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake forward                              | 0.116 k allocs: 5.73 kB   |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake reverse                              | 0.407 k allocs: 0.0376 MB |
| AD gradients/Modified LogNormal log-link logpdf/ReverseDiff (tape)                            | 0.469 k allocs: 17.8 kB   |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme forward                       | 0.285 k allocs: 13.2 kB   |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme reverse                       | 0.112 k allocs: 9.47 kB   |
| AD gradients/Modified discrete logit-link per-bin logpdf/ForwardDiff                          | 0.062 k allocs: 5.36 kB   |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake forward                     | 0.896 k allocs: 0.0399 MB |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake reverse                     | 1.2 k allocs: 0.104 MB    |
| AD gradients/Modified discrete logit-link per-bin logpdf/ReverseDiff (tape)                   | 1.04 k allocs: 0.0419 MB  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme forward     | 0.204 k allocs: 6.84 kB   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ForwardDiff        | 0.056 k allocs: 1.75 kB   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake forward   | 1.45 k allocs: 0.0668 MB  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ReverseDiff (tape) | 10.1 k allocs: 0.392 MB   |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme forward                         | 0.042 k allocs: 1.89 kB   |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme reverse                         | 14  allocs: 0.859 kB      |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ForwardDiff                            | 15  allocs: 1.06 kB       |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake forward                       | 0.156 k allocs: 8.31 kB   |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake reverse                       | 0.371 k allocs: 23.2 kB   |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ReverseDiff (tape)                     | 0.261 k allocs: 10.7 kB   |
| AD gradients/Thinned convolved series sum/Enzyme forward                                      | 0.035 k allocs: 1.53 kB   |
| AD gradients/Thinned convolved series sum/Enzyme reverse                                      | 12  allocs: 0.672 kB      |
| AD gradients/Thinned convolved series sum/ForwardDiff                                         | 13  allocs: 0.922 kB      |
| AD gradients/Thinned convolved series sum/Mooncake forward                                    | 0.128 k allocs: 6.67 kB   |
| AD gradients/Thinned convolved series sum/Mooncake reverse                                    | 0.241 k allocs: 20.6 kB   |
| AD gradients/Thinned convolved series sum/ReverseDiff (tape)                                  | 0.527 k allocs: 20.5 kB   |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme forward                           | 20  allocs: 0.641 kB      |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme reverse                           | 2  allocs: 0.0781 kB      |
| AD gradients/Transformed cumulative LogNormal logpdf/ForwardDiff                              | 7  allocs: 0.266 kB       |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake forward                         | 0.083 k allocs: 4.36 kB   |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake reverse                         | 0.26 k allocs: 25 kB      |
| AD gradients/Transformed cumulative LogNormal logpdf/ReverseDiff (tape)                       | 0.263 k allocs: 10.6 kB   |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme forward                     | 20  allocs: 0.641 kB      |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme reverse                     | 2  allocs: 0.0781 kB      |
| AD gradients/Transformed series_transform LogNormal logpdf/ForwardDiff                        | 7  allocs: 0.266 kB       |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake forward                   | 0.083 k allocs: 4.36 kB   |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake reverse                   | 0.26 k allocs: 25 kB      |
| AD gradients/Transformed series_transform LogNormal logpdf/ReverseDiff (tape)                 | 0.263 k allocs: 10.6 kB   |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme forward                                 | 20  allocs: 0.641 kB      |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme reverse                                 | 2  allocs: 0.0781 kB      |
| AD gradients/Transformed thin LogNormal logpdf/ForwardDiff                                    | 7  allocs: 0.266 kB       |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake forward                               | 0.083 k allocs: 4.36 kB   |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake reverse                               | 0.26 k allocs: 25 kB      |
| AD gradients/Transformed thin LogNormal logpdf/ReverseDiff (tape)                             | 0.263 k allocs: 10.6 kB   |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme forward                           | 28  allocs: 1.03 kB       |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme reverse                           | 2  allocs: 0.0938 kB      |
| AD gradients/Weighted Affine LogNormal nested logpdf/ForwardDiff                              | 7  allocs: 0.516 kB       |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake forward                         | 0.125 k allocs: 6.53 kB   |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake reverse                         | 0.307 k allocs: 14.6 kB   |
| AD gradients/Weighted Affine LogNormal nested logpdf/ReverseDiff (tape)                       | 0.333 k allocs: 13.3 kB   |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme forward                 | 24  allocs: 0.719 kB      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme reverse                 | 2  allocs: 0.0781 kB      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ForwardDiff                    | 7  allocs: 0.297 kB       |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake forward               | 0.093 k allocs: 5.05 kB   |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake reverse               | 0.307 k allocs: 0.0348 MB |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ReverseDiff (tape)             | 0.294 k allocs: 11.7 kB   |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme forward                                  | 24  allocs: 0.719 kB      |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme reverse                                  | 2  allocs: 0.0781 kB      |
| AD gradients/Weighted LogNormal scalar logpdf/ForwardDiff                                     | 7  allocs: 0.297 kB       |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake forward                                | 0.097 k allocs: 5.39 kB   |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake reverse                                | 0.335 k allocs: 0.0447 MB |
| AD gradients/Weighted LogNormal scalar logpdf/ReverseDiff (tape)                              | 0.294 k allocs: 11.7 kB   |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme forward                         | 0.662 k allocs: 25.7 kB   |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme reverse                         | 1.61 k allocs: 0.074 MB   |
| AD gradients/Weighted Sequential observed-total logpdf/ForwardDiff                            | 0.198 k allocs: 10.1 kB   |
| AD gradients/Weighted Sequential observed-total logpdf/ReverseDiff (tape)                     | 0.0386 M allocs: 1.52 MB  |
| Affine/LogNormal/ccdf                                                                         | 2  allocs: 0.906 kB       |
| Affine/LogNormal/cdf                                                                          | 2  allocs: 0.906 kB       |
| Affine/LogNormal/construction                                                                 | 0  allocs: 0 B            |
| Affine/LogNormal/logpdf                                                                       | 2  allocs: 0.906 kB       |
| Affine/LogNormal/pdf                                                                          | 2  allocs: 0.906 kB       |
| Affine/LogNormal/quantile                                                                     | 2  allocs: 0.219 kB       |
| Affine/LogNormal/rand                                                                         | 2  allocs: 0.906 kB       |
| Baseline/LogNormal/ccdf                                                                       | 2  allocs: 0.906 kB       |
| Baseline/LogNormal/cdf                                                                        | 2  allocs: 0.906 kB       |
| Baseline/LogNormal/construction                                                               | 0  allocs: 0 B            |
| Baseline/LogNormal/logpdf                                                                     | 2  allocs: 0.906 kB       |
| Baseline/LogNormal/pdf                                                                        | 2  allocs: 0.906 kB       |
| Baseline/LogNormal/quantile                                                                   | 2  allocs: 0.219 kB       |
| Baseline/LogNormal/rand                                                                       | 2  allocs: 0.906 kB       |
| Modified/IdentityLink/ccdf                                                                    | 2  allocs: 0.906 kB       |
| Modified/IdentityLink/cdf                                                                     | 2  allocs: 0.906 kB       |
| Modified/IdentityLink/construction                                                            | 0  allocs: 0 B            |
| Modified/IdentityLink/logpdf                                                                  | 2  allocs: 0.906 kB       |
| Modified/IdentityLink/pdf                                                                     | 2  allocs: 0.906 kB       |
| Modified/IdentityLink/quantile                                                                | 2  allocs: 0.219 kB       |
| Modified/IdentityLink/rand                                                                    | 2  allocs: 0.906 kB       |
| Modified/LogLink/ccdf                                                                         | 2  allocs: 0.906 kB       |
| Modified/LogLink/cdf                                                                          | 2  allocs: 0.906 kB       |
| Modified/LogLink/construction                                                                 | 0  allocs: 0 B            |
| Modified/LogLink/logpdf                                                                       | 2  allocs: 0.906 kB       |
| Modified/LogLink/pdf                                                                          | 2  allocs: 0.906 kB       |
| Modified/LogLink/quantile                                                                     | 2  allocs: 0.219 kB       |
| Modified/LogLink/rand                                                                         | 2  allocs: 0.906 kB       |
| Transformed/cumulative/cdf                                                                    | 2  allocs: 0.906 kB       |
| Transformed/cumulative/construction                                                           | 0  allocs: 0 B            |
| Transformed/cumulative/logpdf                                                                 | 2  allocs: 0.906 kB       |
| Transformed/cumulative/rand                                                                   | 2  allocs: 0.906 kB       |
| Transformed/thin/cdf                                                                          | 2  allocs: 0.906 kB       |
| Transformed/thin/construction                                                                 | 0  allocs: 0 B            |
| Transformed/thin/logpdf                                                                       | 2  allocs: 0.906 kB       |
| Transformed/thin/rand                                                                         | 2  allocs: 0.906 kB       |
| Weighted/Product/construction                                                                 | 3  allocs: 2.45 kB        |
| Weighted/Product/logpdf                                                                       | 6  allocs: 2.72 kB        |
| Weighted/scalar/construction                                                                  | 0  allocs: 0 B            |
| Weighted/scalar/logpdf                                                                        | 2  allocs: 0.906 kB       |
| time_to_load                                                                                  | 0.2 k allocs: 11.8 kB     |

