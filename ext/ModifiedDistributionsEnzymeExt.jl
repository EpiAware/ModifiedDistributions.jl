# ModifiedDistributions × Enzyme
#
# Marks `_quadgk_plan` non-differentiable under Enzyme so adaptive quadrature
# mesh planning (`_clamp_knots`, `quadgk_segbuf`, `cachedrule`) stays outside
# AD while the pure-Julia Kronrod summation differentiates cleanly through any
# active or `MixedDuplicated` integrand.
#
# Marks `_bracket_root` inactive too: a bracketed quantile is a constant, and
# its derivative comes from the implicit-function Newton step that follows it,
# so Enzyme must not differentiate the bracketing loop.
module ModifiedDistributionsEnzymeExt

using Enzyme: EnzymeRules
using ModifiedDistributions: _quadgk_plan, _bracket_root

EnzymeRules.inactive(::typeof(_quadgk_plan), args...) = nothing
EnzymeRules.inactive(::typeof(_bracket_root), args...) = nothing

end # module
