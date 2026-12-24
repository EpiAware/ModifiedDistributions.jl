# ModifiedDistributions × Mooncake
#
# Marks as zero-derivative what is computed on primal values: the mesh of a
# numeric integral, the height a tilted density is scaled by, the points where a
# hazard is cut off at zero, and the root a quantile is bracketed to. The
# arithmetic after each of them carries the derivative.
module ModifiedDistributionsMooncakeExt

using Mooncake: Mooncake
using ModifiedDistributions: _integral_plan, _bracket_root, _log_peak,
    _clamp_points, _hazard_crossings, _low_end, _open_ends, _batch_plan,
    _batch_knots, _hazard_falls, _density_falls,
    _end_densities, _to_ordinary

Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_integral_plan), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_bracket_root), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_log_peak), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_hazard_crossings), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_clamp_points), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_low_end), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_open_ends), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_batch_plan), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_batch_knots), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_hazard_falls), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_density_falls), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_end_densities), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_to_ordinary), Vararg}
)

end # module
