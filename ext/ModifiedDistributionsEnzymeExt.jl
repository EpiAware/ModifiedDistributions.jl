# ModifiedDistributions × Enzyme
#
# Marks inactive what is computed on primal values: the mesh of a numeric
# integral, the height a tilted density is scaled by, the points where a hazard
# is cut off at zero, and the root a quantile is bracketed to. The arithmetic
# after each of them carries the derivative.
module ModifiedDistributionsEnzymeExt

using Enzyme: Annotation, BatchDuplicated, Const, Duplicated, EnzymeRules
using ModifiedDistributions: _integral_plan, _bracket_root, _log_peak,
    _clamp_points, _hazard_crossings, _low_end, _open_ends, _batch_plan,
    _batch_knots, _hazard_falls, _density_falls, _moving_edges,
    _starts_late, _end_densities, _to_ordinary, _hazard_walk,
    _hazard_walk_back!, _HeldFloat

EnzymeRules.inactive(::typeof(_integral_plan), args...) = nothing
EnzymeRules.inactive(::typeof(_bracket_root), args...) = nothing
EnzymeRules.inactive(::typeof(_log_peak), args...) = nothing
EnzymeRules.inactive(::typeof(_hazard_crossings), args...) = nothing
EnzymeRules.inactive(::typeof(_clamp_points), args...) = nothing
EnzymeRules.inactive(::typeof(_low_end), args...) = nothing
EnzymeRules.inactive(::typeof(_open_ends), args...) = nothing
EnzymeRules.inactive(::typeof(_batch_plan), args...) = nothing
EnzymeRules.inactive(::typeof(_batch_knots), args...) = nothing
EnzymeRules.inactive(::typeof(_hazard_falls), args...) = nothing
EnzymeRules.inactive(::typeof(_density_falls), args...) = nothing
EnzymeRules.inactive(::typeof(_end_densities), args...) = nothing
EnzymeRules.inactive(::typeof(_moving_edges), args...) = nothing
EnzymeRules.inactive(::typeof(_starts_late), args...) = nothing
EnzymeRules.inactive(::typeof(_to_ordinary), args...) = nothing


# The walk along the hazards of many dates, in reverse only. The result is
# copied, because a caller can write over it before the reverse pass.
function EnzymeRules.augmented_primal(
        config::EnzymeRules.RevConfigWidth{W}, ::Const{typeof(_hazard_walk)},
        ::Type{<:Annotation}, base::Annotation{Vector{P}},
        effects::Annotation{<:Union{Vector{P}, Matrix{P}}}, dates::Const{Int}
    ) where {W, P <: _HeldFloat}
    out = _hazard_walk(base.val, effects.val, dates.val)
    shadow = if !EnzymeRules.needs_shadow(config)
        nothing
    elseif W == 1
        zero(out)
    else
        ntuple(_ -> zero(out), Val(W))
    end
    kept = shadow === nothing ? nothing :
        (EnzymeRules.needs_primal(config) ? copy(out) : out)
    return EnzymeRules.AugmentedReturn(
        EnzymeRules.needs_primal(config) ? out : nothing, shadow,
        (kept, shadow)
    )
end
function EnzymeRules.reverse(
        ::EnzymeRules.RevConfigWidth{W}, ::Const{typeof(_hazard_walk)},
        ::Type{<:Annotation}, (out, shadow), base::Annotation{Vector{P}},
        effects::Annotation{<:Union{Vector{P}, Matrix{P}}}, ::Const{Int}
    ) where {W, P <: _HeldFloat}
    if shadow !== nothing
        for i in 1:W
            dout = W == 1 ? shadow : shadow[i]
            _hazard_walk_back!(_shadow(base, i), _shadow(effects, i), out, dout)
            fill!(dout, 0)
        end
    end
    return nothing, nothing, nothing
end
_shadow(::Const, i) = nothing
_shadow(x::Duplicated, i) = _own_shadow(x.dval, x.val)
_shadow(x::BatchDuplicated, i) = _own_shadow(x.dval[i], x.val)
# With runtime activity a constant array is its own shadow.
_own_shadow(dval, val) = dval === val ? nothing : dval

end # module
