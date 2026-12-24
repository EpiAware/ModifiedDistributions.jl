# ModifiedDistributions × Enzyme
#
# Marks inactive what is computed on primal values: the mesh of a numeric
# integral, the height a tilted density is scaled by, the points where a hazard
# is cut off at zero, and the root a quantile is bracketed to. The arithmetic
# after each of them carries the derivative.
module ModifiedDistributionsEnzymeExt

using Enzyme: EnzymeRules
using ModifiedDistributions: _integral_plan, _bracket_root, _log_peak,
    _clamp_points, _hazard_crossings, _low_end, _open_ends, _batch_plan,
    _batch_knots, _hazard_falls, _density_falls,
    _end_densities, _to_ordinary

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
EnzymeRules.inactive(::typeof(_to_ordinary), args...) = nothing

end # module
