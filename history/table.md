|                                                                                               | 2b8d4ce9616d7b...  |
|:----------------------------------------------------------------------------------------------|:------------------:|
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme forward                               | 4.72 ± 0.15 μs     |
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme reverse                               | 0.239 ± 0.018 μs   |
| AD gradients/Affine LogNormal scale+shift logpdf/ForwardDiff                                  | 0.754 ± 0.038 μs   |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake forward                             | 12.3 ± 0.44 μs     |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake reverse                             | 13.6 ± 0.76 μs     |
| AD gradients/Affine LogNormal scale+shift logpdf/ReverseDiff (tape)                           | 16.7 ± 1.1 μs      |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme forward                           | 5.01 ± 0.061 μs    |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme reverse                           | 1.6 ± 0.4 μs       |
| AD gradients/Modified LogNormal identity-link logpdf/ForwardDiff                              | 0.915 ± 0.075 μs   |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake forward                         | 17.3 ± 0.61 μs     |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake reverse                         | 0.0329 ± 0.0042 ms |
| AD gradients/Modified LogNormal identity-link logpdf/ReverseDiff (tape)                       | 30.9 ± 1.5 μs      |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme forward                                | 4.88 ± 0.069 μs    |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme reverse                                | 0.657 ± 0.0034 μs  |
| AD gradients/Modified LogNormal log-link logpdf/ForwardDiff                                   | 0.811 ± 0.054 μs   |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake forward                              | 16.4 ± 0.59 μs     |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake reverse                              | 0.032 ± 0.0052 ms  |
| AD gradients/Modified LogNormal log-link logpdf/ReverseDiff (tape)                            | 26.8 ± 1.6 μs      |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme forward                       | 10.1 ± 1.2 μs      |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme reverse                       | 11.9 ± 2.2 μs      |
| AD gradients/Modified discrete logit-link per-bin logpdf/ForwardDiff                          | 3.21 ± 0.55 μs     |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake forward                     | 0.0515 ± 0.0083 ms |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake reverse                     | 0.0934 ± 0.0092 ms |
| AD gradients/Modified discrete logit-link per-bin logpdf/ReverseDiff (tape)                   | 0.045 ± 0.0043 ms  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme forward     | 0.162 ± 0.0015 ms  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ForwardDiff        | 0.132 ± 0.00097 ms |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake forward   | 0.7 ± 0.014 ms     |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ReverseDiff (tape) | 0.688 ± 0.064 ms   |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme forward                         | 5.73 ± 0.27 μs     |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme reverse                         | 1.06 ± 0.13 μs     |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ForwardDiff                            | 0.812 ± 0.061 μs   |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake forward                       | 14.3 ± 0.83 μs     |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake reverse                       | 21.2 ± 1.1 μs      |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ReverseDiff (tape)                     | 13.6 ± 0.81 μs     |
| AD gradients/Thinned convolved series sum/Enzyme forward                                      | 7.52 ± 0.29 μs     |
| AD gradients/Thinned convolved series sum/Enzyme reverse                                      | 3.19 ± 0.12 μs     |
| AD gradients/Thinned convolved series sum/ForwardDiff                                         | 2.86 ± 0.055 μs    |
| AD gradients/Thinned convolved series sum/Mooncake forward                                    | 17.2 ± 0.89 μs     |
| AD gradients/Thinned convolved series sum/Mooncake reverse                                    | 23.1 ± 2.4 μs      |
| AD gradients/Thinned convolved series sum/ReverseDiff (tape)                                  | 0.0331 ± 0.0017 ms |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme forward                           | 4.58 ± 0.061 μs    |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme reverse                           | 0.177 ± 0.018 μs   |
| AD gradients/Transformed cumulative LogNormal logpdf/ForwardDiff                              | 0.546 ± 0.065 μs   |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake forward                         | 8.55 ± 0.3 μs      |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake reverse                         | 19.3 ± 1.4 μs      |
| AD gradients/Transformed cumulative LogNormal logpdf/ReverseDiff (tape)                       | 14.5 ± 0.67 μs     |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme forward                     | 4.57 ± 0.059 μs    |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme reverse                     | 0.176 ± 0.018 μs   |
| AD gradients/Transformed series_transform LogNormal logpdf/ForwardDiff                        | 0.536 ± 0.065 μs   |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake forward                   | 8.57 ± 0.27 μs     |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake reverse                   | 19.1 ± 5 μs        |
| AD gradients/Transformed series_transform LogNormal logpdf/ReverseDiff (tape)                 | 14.4 ± 0.71 μs     |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme forward                                 | 4.57 ± 0.1 μs      |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme reverse                                 | 0.176 ± 0.018 μs   |
| AD gradients/Transformed thin LogNormal logpdf/ForwardDiff                                    | 0.53 ± 0.066 μs    |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake forward                               | 8.49 ± 0.31 μs     |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake reverse                               | 19.6 ± 5.1 μs      |
| AD gradients/Transformed thin LogNormal logpdf/ReverseDiff (tape)                             | 14.5 ± 0.73 μs     |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme forward                           | 5.55 ± 0.12 μs     |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme reverse                           | 0.266 ± 0.023 μs   |
| AD gradients/Weighted Affine LogNormal nested logpdf/ForwardDiff                              | 0.754 ± 0.036 μs   |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake forward                         | 12.9 ± 0.54 μs     |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake reverse                         | 15.5 ± 0.8 μs      |
| AD gradients/Weighted Affine LogNormal nested logpdf/ReverseDiff (tape)                       | 18.3 ± 1.1 μs      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme forward                 | 5.33 ± 0.066 μs    |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme reverse                 | 0.333 ± 0.0054 μs  |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ForwardDiff                    | 0.572 ± 0.059 μs   |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake forward               | 8.97 ± 0.33 μs     |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake reverse               | 24.7 ± 3.1 μs      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ReverseDiff (tape)             | 16.6 ± 0.93 μs     |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme forward                                  | 5.33 ± 0.073 μs    |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme reverse                                  | 0.334 ± 0.0038 μs  |
| AD gradients/Weighted LogNormal scalar logpdf/ForwardDiff                                     | 0.57 ± 0.058 μs    |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake forward                                | 9.05 ± 0.31 μs     |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake reverse                                | 30.6 ± 3 μs        |
| AD gradients/Weighted LogNormal scalar logpdf/ReverseDiff (tape)                              | 16.5 ± 0.83 μs     |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme forward                         | 0.102 ± 0.0036 ms  |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme reverse                         | 0.247 ± 0.014 ms   |
| AD gradients/Weighted Sequential observed-total logpdf/ForwardDiff                            | 0.0643 ± 0.0015 ms |
| AD gradients/Weighted Sequential observed-total logpdf/ReverseDiff (tape)                     | 2.36 ± 0.18 ms     |
| Affine/LogNormal/ccdf                                                                         | 4.01 ± 0.32 μs     |
| Affine/LogNormal/cdf                                                                          | 4.03 ± 0.31 μs     |
| Affine/LogNormal/construction                                                                 | 2.69 ± 0.084 ns    |
| Affine/LogNormal/logpdf                                                                       | 2.27 ± 0.29 μs     |
| Affine/LogNormal/pdf                                                                          | 2.86 ± 0.29 μs     |
| Affine/LogNormal/quantile                                                                     | 0.361 ± 0.012 μs   |
| Affine/LogNormal/rand                                                                         | 2.13 ± 0.29 μs     |
| Baseline/LogNormal/ccdf                                                                       | 3.84 ± 0.26 μs     |
| Baseline/LogNormal/cdf                                                                        | 3.83 ± 0.32 μs     |
| Baseline/LogNormal/construction                                                               | 1.35 ± 0.014 ns    |
| Baseline/LogNormal/logpdf                                                                     | 1.46 ± 0.27 μs     |
| Baseline/LogNormal/pdf                                                                        | 1.83 ± 0.26 μs     |
| Baseline/LogNormal/quantile                                                                   | 0.346 ± 0.012 μs   |
| Baseline/LogNormal/rand                                                                       | 0.945 ± 0.033 μs   |
| Modified/IdentityLink/ccdf                                                                    | 5.07 ± 0.17 μs     |
| Modified/IdentityLink/cdf                                                                     | 5.49 ± 0.069 μs    |
| Modified/IdentityLink/construction                                                            | 3.03 ± 0.006 ns    |
| Modified/IdentityLink/logpdf                                                                  | 9.66 ± 0.066 μs    |
| Modified/IdentityLink/pdf                                                                     | 10.9 ± 0.048 μs    |
| Modified/IdentityLink/quantile                                                                | 0.122 ± 0.00016 ms |
| Modified/IdentityLink/rand                                                                    | 0.615 ± 0.018 ms   |
| Modified/LogLink/ccdf                                                                         | 5.66 ± 0.062 μs    |
| Modified/LogLink/cdf                                                                          | 6.14 ± 0.046 μs    |
| Modified/LogLink/construction                                                                 | 2.35 ± 0.004 ns    |
| Modified/LogLink/logpdf                                                                       | 6.36 ± 0.049 μs    |
| Modified/LogLink/pdf                                                                          | 7.52 ± 0.049 μs    |
| Modified/LogLink/quantile                                                                     | 0.725 ± 0.023 μs   |
| Modified/LogLink/rand                                                                         | 4.52 ± 0.23 μs     |
| Transformed/cumulative/cdf                                                                    | 3.83 ± 0.32 μs     |
| Transformed/cumulative/construction                                                           | 2.36 ± 0.017 ns    |
| Transformed/cumulative/logpdf                                                                 | 1.45 ± 0.26 μs     |
| Transformed/cumulative/rand                                                                   | 0.945 ± 0.026 μs   |
| Transformed/thin/cdf                                                                          | 3.83 ± 0.32 μs     |
| Transformed/thin/construction                                                                 | 2.71 ± 0.007 ns    |
| Transformed/thin/logpdf                                                                       | 1.44 ± 0.28 μs     |
| Transformed/thin/rand                                                                         | 0.945 ± 0.026 μs   |
| Weighted/Product/construction                                                                 | 0.352 ± 0.092 μs   |
| Weighted/Product/logpdf                                                                       | 2.51 ± 0.19 μs     |
| Weighted/scalar/construction                                                                  | 2.69 ± 0.005 ns    |
| Weighted/scalar/logpdf                                                                        | 1.43 ± 0.27 μs     |
| time_to_load                                                                                  | 0.578 ± 0.0016 s   |

|                                                                                               | 2b8d4ce9616d7b...         |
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

