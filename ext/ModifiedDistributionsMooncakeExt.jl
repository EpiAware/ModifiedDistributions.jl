# ModifiedDistributions × Mooncake
#
# Marks as zero-derivative what is computed on primal values: the mesh of a
# numeric integral, the height a tilted density is scaled by, and the root a
# quantile is bracketed to. The arithmetic after each of them carries the
# derivative.
module ModifiedDistributionsMooncakeExt

using Mooncake: Mooncake
using ModifiedDistributions: _quadgk_plan, _bracket_root, _log_peak

Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_quadgk_plan), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_bracket_root), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_log_peak), Vararg}
)

end # module
