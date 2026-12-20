# ModifiedDistributions × Mooncake
#
# Marks `_quadgk_plan` zero-derivative under Mooncake (forward and reverse) so
# Mooncake skips `QuadGK.cachedrule` (`try/catch`) and adaptive mesh planning
# while differentiating the pure-Julia Kronrod summation cleanly.
#
# Marks `_bracket_root` zero-derivative too: a bracketed quantile is a
# constant, and its derivative comes from the implicit-function Newton step
# that follows it.
module ModifiedDistributionsMooncakeExt

using Mooncake: Mooncake
using ModifiedDistributions: _quadgk_plan, _bracket_root

Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_quadgk_plan), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_bracket_root), Vararg}
)

end # module
