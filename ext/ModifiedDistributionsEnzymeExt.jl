# ModifiedDistributions × Enzyme
#
# Marks inactive what is computed on primal values: the mesh of a numeric
# integral, the height a tilted density is scaled by, and the root a quantile is
# bracketed to. The arithmetic after each of them carries the derivative.
module ModifiedDistributionsEnzymeExt

using Enzyme: EnzymeRules
using ModifiedDistributions: _quadgk_plan, _bracket_root, _log_peak

EnzymeRules.inactive(::typeof(_quadgk_plan), args...) = nothing
EnzymeRules.inactive(::typeof(_bracket_root), args...) = nothing
EnzymeRules.inactive(::typeof(_log_peak), args...) = nothing

end # module
