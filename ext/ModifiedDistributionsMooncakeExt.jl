# ModifiedDistributions × Mooncake
#
# Marks `_quadgk_plan` zero-derivative under Mooncake (forward and reverse) so
# Mooncake skips `QuadGK.cachedrule` (`try/catch`) and adaptive mesh planning
# while differentiating the pure-Julia Kronrod summation cleanly.
module ModifiedDistributionsMooncakeExt

using Mooncake: Mooncake
using ModifiedDistributions: _quadgk_plan

Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_quadgk_plan), Vararg}
)

end # module
