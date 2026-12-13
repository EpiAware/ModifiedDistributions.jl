# ModifiedDistributions × ConvolvedDistributions
#
# Integrates modifier wrappers with ConvolvedDistributions' distribution-level
# convolution (`Convolved`).
#
# `Convolved` / `Difference` themselves need no modifier methods: both are
# univariate, so the modifier constructors accept them directly and
# `get_dist`'s default identity is correct (they are combined distributions,
# not modifiers — there is nothing to unwrap).
#
# What does need methods here: batched-evaluation traits for `Convolved`, so
# wrapped convolutions delegate whole-vector `logpdf`, `pdf`, and `cdf` calls in
# one solve. The AD-safe hook family and primal reconstruction that the
# convolution kernels rely on live in ModifiedDistributions itself
# (src/ad_safe.jl), since they do not depend on ConvolvedDistributions.
#
# Function owner: `_has_batched_method` is owned by ModifiedDistributions.
# Type owner: ModifiedDistributions (`Transformed`, ...) and
# ConvolvedDistributions (`Convolved`).
module ModifiedDistributionsConvolvedDistributionsExt

import ModifiedDistributions: _has_batched_method
using ConvolvedDistributions: Convolved
using Distributions: Distributions, pdf, cdf

# --- Batched-evaluation traits --------------------------------------------

# A `Convolved` provides specialised whole-batch `logpdf`, `pdf` and `cdf`
# (one quadrature solve for the batch), so a modifier wrapping one should
# delegate vector observations in a single call rather than a scalar map.
# The remaining cdf-family functions have no batched `Convolved` methods, so
# they keep the default scalar-map path.
_has_batched_method(::typeof(Distributions.logpdf), ::Convolved) = true
_has_batched_method(::typeof(pdf), ::Convolved) = true
_has_batched_method(::typeof(cdf), ::Convolved) = true

end # module
