|                                                                                               | 625383641347ed...   |
|:----------------------------------------------------------------------------------------------|:-------------------:|
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme forward                               | 4.8 ± 0.13 μs       |
| AD gradients/Affine LogNormal scale+shift logpdf/Enzyme reverse                               | 0.268 ± 0.004 μs    |
| AD gradients/Affine LogNormal scale+shift logpdf/ForwardDiff                                  | 0.685 ± 0.011 μs    |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake forward                             | 12.5 ± 0.81 μs      |
| AD gradients/Affine LogNormal scale+shift logpdf/Mooncake reverse                             | 13.8 ± 0.88 μs      |
| AD gradients/Affine LogNormal scale+shift logpdf/ReverseDiff (tape)                           | 17 ± 1.2 μs         |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme forward                           | 3.75 ± 0.27 μs      |
| AD gradients/Modified LogNormal identity-link logpdf/Enzyme reverse                           | 0.931 ± 0.046 μs    |
| AD gradients/Modified LogNormal identity-link logpdf/ForwardDiff                              | 0.694 ± 0.006 μs    |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake forward                         | 13.5 ± 0.48 μs      |
| AD gradients/Modified LogNormal identity-link logpdf/Mooncake reverse                         | 25.5 ± 5.2 μs       |
| AD gradients/Modified LogNormal identity-link logpdf/ReverseDiff (tape)                       | 22.8 ± 0.51 μs      |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme forward                                | 3.61 ± 0.12 μs      |
| AD gradients/Modified LogNormal log-link logpdf/Enzyme reverse                                | 0.516 ± 0.004 μs    |
| AD gradients/Modified LogNormal log-link logpdf/ForwardDiff                                   | 0.572 ± 0.008 μs    |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake forward                              | 12.7 ± 0.53 μs      |
| AD gradients/Modified LogNormal log-link logpdf/Mooncake reverse                              | 24 ± 4.8 μs         |
| AD gradients/Modified LogNormal log-link logpdf/ReverseDiff (tape)                            | 20.3 ± 1.2 μs       |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme forward                       | 7.72 ± 1.5 μs       |
| AD gradients/Modified discrete logit-link per-bin logpdf/Enzyme reverse                       | 8.98 ± 2.3 μs       |
| AD gradients/Modified discrete logit-link per-bin logpdf/ForwardDiff                          | 1.35 ± 0.2 μs       |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake forward                     | 0.0403 ± 0.0065 ms  |
| AD gradients/Modified discrete logit-link per-bin logpdf/Mooncake reverse                     | 0.0738 ± 0.007 ms   |
| AD gradients/Modified discrete logit-link per-bin logpdf/ReverseDiff (tape)                   | 0.034 ± 0.0019 ms   |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Enzyme forward     | 0.118 ± 0.00076 ms  |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ForwardDiff        | 0.0948 ± 0.00026 ms |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/Mooncake forward   | 0.523 ± 0.014 ms    |
| AD gradients/Modified numeric quadrature clamped additive LogNormal logpdf/ReverseDiff (tape) | 0.463 ± 0.055 ms    |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme forward                         | 4.58 ± 0.22 μs      |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Enzyme reverse                         | 0.811 ± 0.4 μs      |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ForwardDiff                            | 0.52 ± 0.13 μs      |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake forward                       | 13 ± 0.73 μs        |
| AD gradients/Product{Weighted} LogNormal vector logpdf/Mooncake reverse                       | 20.2 ± 1.3 μs       |
| AD gradients/Product{Weighted} LogNormal vector logpdf/ReverseDiff (tape)                     | 11.2 ± 0.49 μs      |
| AD gradients/Thinned convolved series sum/Enzyme forward                                      | 6.55 ± 0.17 μs      |
| AD gradients/Thinned convolved series sum/Enzyme reverse                                      | 2.9 ± 0.03 μs       |
| AD gradients/Thinned convolved series sum/ForwardDiff                                         | 2.79 ± 1.1 μs       |
| AD gradients/Thinned convolved series sum/Mooncake forward                                    | 16.1 ± 0.71 μs      |
| AD gradients/Thinned convolved series sum/Mooncake reverse                                    | 21.3 ± 2.3 μs       |
| AD gradients/Thinned convolved series sum/ReverseDiff (tape)                                  | 25.1 ± 0.74 μs      |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme forward                           | 3.72 ± 0.081 μs     |
| AD gradients/Transformed cumulative LogNormal logpdf/Enzyme reverse                           | 0.191 ± 0.01 μs     |
| AD gradients/Transformed cumulative LogNormal logpdf/ForwardDiff                              | 0.441 ± 0.01 μs     |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake forward                         | 7.62 ± 0.44 μs      |
| AD gradients/Transformed cumulative LogNormal logpdf/Mooncake reverse                         | 18 ± 4 μs           |
| AD gradients/Transformed cumulative LogNormal logpdf/ReverseDiff (tape)                       | 11.4 ± 0.48 μs      |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme forward                     | 3.74 ± 0.1 μs       |
| AD gradients/Transformed series_transform LogNormal logpdf/Enzyme reverse                     | 0.191 ± 0.01 μs     |
| AD gradients/Transformed series_transform LogNormal logpdf/ForwardDiff                        | 0.441 ± 0.01 μs     |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake forward                   | 7.66 ± 0.44 μs      |
| AD gradients/Transformed series_transform LogNormal logpdf/Mooncake reverse                   | 18.6 ± 2.3 μs       |
| AD gradients/Transformed series_transform LogNormal logpdf/ReverseDiff (tape)                 | 11.6 ± 0.48 μs      |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme forward                                 | 3.7 ± 0.09 μs       |
| AD gradients/Transformed thin LogNormal logpdf/Enzyme reverse                                 | 0.191 ± 0.01 μs     |
| AD gradients/Transformed thin LogNormal logpdf/ForwardDiff                                    | 0.451 ± 0.001 μs    |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake forward                               | 7.81 ± 0.52 μs      |
| AD gradients/Transformed thin LogNormal logpdf/Mooncake reverse                               | 17.6 ± 3.8 μs       |
| AD gradients/Transformed thin LogNormal logpdf/ReverseDiff (tape)                             | 11.8 ± 0.86 μs      |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme forward                           | 3.55 ± 0.1 μs       |
| AD gradients/Weighted Affine LogNormal nested logpdf/Enzyme reverse                           | 0.21 ± 0.01 μs      |
| AD gradients/Weighted Affine LogNormal nested logpdf/ForwardDiff                              | 0.421 ± 0.011 μs    |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake forward                         | 9.4 ± 0.74 μs       |
| AD gradients/Weighted Affine LogNormal nested logpdf/Mooncake reverse                         | 11.1 ± 1.1 μs       |
| AD gradients/Weighted Affine LogNormal nested logpdf/ReverseDiff (tape)                       | 10.4 ± 0.84 μs      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme forward                 | 3.25 ± 0.08 μs      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Enzyme reverse                 | 0.24 ± 0.001 μs     |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ForwardDiff                    | 0.35 ± 0.001 μs     |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake forward               | 6.41 ± 0.58 μs      |
| AD gradients/Weighted LogNormal observation-time weight logpdf/Mooncake reverse               | 18.3 ± 3.5 μs       |
| AD gradients/Weighted LogNormal observation-time weight logpdf/ReverseDiff (tape)             | 9.7 ± 1.1 μs        |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme forward                                  | 3.31 ± 0.08 μs      |
| AD gradients/Weighted LogNormal scalar logpdf/Enzyme reverse                                  | 0.241 ± 0.01 μs     |
| AD gradients/Weighted LogNormal scalar logpdf/ForwardDiff                                     | 0.35 ± 0.001 μs     |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake forward                                | 6.32 ± 0.5 μs       |
| AD gradients/Weighted LogNormal scalar logpdf/Mooncake reverse                                | 22.6 ± 2.8 μs       |
| AD gradients/Weighted LogNormal scalar logpdf/ReverseDiff (tape)                              | 9.9 ± 0.69 μs       |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme forward                         | 0.07 ± 0.0025 ms    |
| AD gradients/Weighted Sequential observed-total logpdf/Enzyme reverse                         | 0.18 ± 0.014 ms     |
| AD gradients/Weighted Sequential observed-total logpdf/ForwardDiff                            | 0.0454 ± 0.0013 ms  |
| AD gradients/Weighted Sequential observed-total logpdf/ReverseDiff (tape)                     | 1.23 ± 0.062 ms     |
| Affine/LogNormal/ccdf                                                                         | 4.02 ± 0.038 μs     |
| Affine/LogNormal/cdf                                                                          | 4.05 ± 0.028 μs     |
| Affine/LogNormal/construction                                                                 | 25 ± 1 ns           |
| Affine/LogNormal/logpdf                                                                       | 2.26 ± 0.063 μs     |
| Affine/LogNormal/pdf                                                                          | 2.84 ± 0.047 μs     |
| Affine/LogNormal/quantile                                                                     | 0.337 ± 0.003 μs    |
| Affine/LogNormal/rand                                                                         | 2.17 ± 0.06 μs      |
| Baseline/LogNormal/ccdf                                                                       | 1.72 ± 0.011 μs     |
| Baseline/LogNormal/cdf                                                                        | 1.71 ± 0.019 μs     |
| Baseline/LogNormal/construction                                                               | 20 ± 0 ns           |
| Baseline/LogNormal/logpdf                                                                     | 0.871 ± 0.001 μs    |
| Baseline/LogNormal/pdf                                                                        | 1.23 ± 0.01 μs      |
| Baseline/LogNormal/quantile                                                                   | 0.23 ± 0.001 μs     |
| Baseline/LogNormal/rand                                                                       | 0.421 ± 0.061 μs    |
| Modified/IdentityLink/ccdf                                                                    | 3.75 ± 0.03 μs      |
| Modified/IdentityLink/cdf                                                                     | 4.09 ± 0.023 μs     |
| Modified/IdentityLink/construction                                                            | 24 ± 1 ns           |
| Modified/IdentityLink/logpdf                                                                  | 7.02 ± 0.029 μs     |
| Modified/IdentityLink/pdf                                                                     | 8.03 ± 0.033 μs     |
| Modified/IdentityLink/quantile                                                                | 0.0878 ± 6.8e-05 ms |
| Modified/IdentityLink/rand                                                                    | 0.445 ± 0.013 ms    |
| Modified/LogLink/ccdf                                                                         | 4.24 ± 0.032 μs     |
| Modified/LogLink/cdf                                                                          | 4.53 ± 0.036 μs     |
| Modified/LogLink/construction                                                                 | 24 ± 1 ns           |
| Modified/LogLink/logpdf                                                                       | 4.75 ± 0.023 μs     |
| Modified/LogLink/pdf                                                                          | 5.59 ± 0.021 μs     |
| Modified/LogLink/quantile                                                                     | 0.534 ± 0.025 μs    |
| Modified/LogLink/rand                                                                         | 3.41 ± 0.17 μs      |
| Transformed/cumulative/cdf                                                                    | 2.09 ± 0.019 μs     |
| Transformed/cumulative/construction                                                           | 20 ± 10 ns          |
| Transformed/cumulative/logpdf                                                                 | 1.27 ± 0.019 μs     |
| Transformed/cumulative/rand                                                                   | 0.541 ± 0.071 μs    |
| Transformed/thin/cdf                                                                          | 2.09 ± 0.011 μs     |
| Transformed/thin/construction                                                                 | 21 ± 10 ns          |
| Transformed/thin/logpdf                                                                       | 1.26 ± 0.01 μs      |
| Transformed/thin/rand                                                                         | 0.551 ± 0.081 μs    |
| Weighted/Product/construction                                                                 | 0.4 ± 0.19 μs       |
| Weighted/Product/logpdf                                                                       | 1.13 ± 0.19 μs      |
| Weighted/scalar/construction                                                                  | 20 ± 1 ns           |
| Weighted/scalar/logpdf                                                                        | 0.892 ± 0.01 μs     |
| time_to_load                                                                                  | 0.466 ± 0.006 s     |

|                                                                                               | 625383641347ed...         |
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

