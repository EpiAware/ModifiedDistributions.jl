# ModifiedDistributions × Mooncake
#
# Marks as zero-derivative what is computed on primal values: the mesh of a
# numeric integral, the height a tilted density is scaled by, the points where a
# hazard is cut off at zero, and the root a quantile is bracketed to. The
# arithmetic after each of them carries the derivative.
module ModifiedDistributionsMooncakeExt

using Mooncake: Mooncake, CoDual, NoRData, primal, tangent, zero_fcodual
using ModifiedDistributions: _integral_plan, _bracket_root, _log_peak,
    _clamp_points, _hazard_crossings, _low_end, _open_ends, _batch_plan,
    _batch_knots, _hazard_falls, _density_falls, _moving_edges,
    _starts_late, _end_densities, _to_ordinary, _hazard_walk,
    _hazard_walk_back!, _HeldFloat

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
    Mooncake.DefaultCtx, Tuple{typeof(_moving_edges), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_starts_late), Vararg}
)
Mooncake.@zero_derivative(
    Mooncake.DefaultCtx, Tuple{typeof(_to_ordinary), Vararg}
)

# The walk along the hazards of many dates, in reverse only.
Mooncake.@is_primitive(
    Mooncake.DefaultCtx, Mooncake.ReverseMode, Tuple{
        typeof(_hazard_walk), Vector{P}, Union{Vector{P}, Matrix{P}}, Int,
    } where {P <: _HeldFloat}
)
function Mooncake.rrule!!(
        ::CoDual{typeof(_hazard_walk)}, base::CoDual{Vector{P}},
        effects::CoDual{<:Union{Vector{P}, Matrix{P}}}, dates::CoDual{Int}
    ) where {P <: _HeldFloat}
    out = zero_fcodual(
        _hazard_walk(primal(base), primal(effects), primal(dates))
    )
    function hazard_walk_pullback(::NoRData)
        _hazard_walk_back!(
            tangent(base), tangent(effects), primal(out), tangent(out)
        )
        return NoRData(), NoRData(), NoRData(), NoRData()
    end
    return out, hazard_walk_pullback
end

end # module
