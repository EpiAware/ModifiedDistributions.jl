# ModifiedDistributions × Enzyme
#
# Marks `_quadgk_plan` non-differentiable under Enzyme so adaptive quadrature
# mesh planning (`_clamp_knots`, `quadgk_segbuf`, `cachedrule`) stays outside
# AD while the pure-Julia Kronrod summation differentiates cleanly through any
# active or `MixedDuplicated` integrand.
module ModifiedDistributionsEnzymeExt

using Enzyme: EnzymeRules
using ModifiedDistributions: _quadgk_plan

EnzymeRules.inactive(::typeof(_quadgk_plan), args...) = nothing

end # module
