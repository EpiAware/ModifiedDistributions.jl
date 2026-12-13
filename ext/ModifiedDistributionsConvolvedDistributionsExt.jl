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
# What does need methods here:
#
# 1. Quadrature window reconstruction. ConvolvedDistributions picks finite
#    integration windows from a quantile of an AD-stripped (primal) copy of
#    a component. Its generic rebuild goes through the type's positional
#    constructor over `params`, which does not hold for wrapper types, so
#    each wrapper gets its own primal reconstruction.
# 2. An AD-safe survival family for `Modified`. The convolution kernels
#    evaluate component CDFs through EpiAwareADTools' `*_ad_safe` helpers so
#    e.g. a Gamma base differentiates under every AD backend. A `Modified`
#    component routes its closed-form survival through the base's AD-safe
#    log-survival to keep that property.
# 3. Batched-evaluation traits for `Convolved`, so wrapped convolutions
#    delegate whole-vector `logpdf`, `pdf`, and `cdf` calls in one solve.
#
# Function owner: the AD-safe hook family (`primal_distribution`, the
# `*_ad_safe` functions) is owned by EpiAwareADTools; `_has_batched_method` is
# owned by ModifiedDistributions. Type owner: ModifiedDistributions
# (`Transformed`, `Affine`, `Weighted`, `Modified`) and ConvolvedDistributions
# (`Convolved`).
module ModifiedDistributionsConvolvedDistributionsExt

# The AD-safe hook family is owned by EpiAwareADTools; import the ones this
# extension extends for `Modified` / peels the primal off for the quadrature
# window.
import EpiAwareADTools: primal_distribution, cdf_ad_safe, ccdf_ad_safe,
    logcdf_ad_safe, logccdf_ad_safe
using EpiAwareADTools: primal
using ModifiedDistributions: Affine, Modified,
    Transformed, Weighted, get_dist, get_scale,
    get_shift, get_effect, get_link,
    _log1mexp, _LogModified, _IdentityModified
import ModifiedDistributions: _has_batched_method
using ConvolvedDistributions: Convolved
using Distributions: Distributions, pdf, cdf

# --- 1. Quadrature window reconstruction ------------------------------------

# ConvolvedDistributions clamps infinite quadrature windows at an extreme
# quantile of an AD-stripped copy of the component, rebuilt by
# `primal_distribution`. Its generic method rebuilds via the positional
# constructor over `params`, which flattens a wrapper's inner parameters
# and so has no matching constructor here. Each wrapper reconstructs
# itself instead.
#
# A forward op / likelihood weight never moves a quantile, so `Transformed`
# and `Weighted` recurse straight to the inner distribution.
primal_distribution(d::Transformed) = primal_distribution(get_dist(d))
primal_distribution(d::Weighted) = primal_distribution(get_dist(d))

# `Affine` and `Modified` do move quantiles, so they rebuild around the
# primal inner distribution with their own parameters stripped to primals.
function primal_distribution(d::Affine)
    return Affine(
        primal_distribution(get_dist(d)), primal(get_scale(d)),
        primal(get_shift(d))
    )
end

function primal_distribution(d::Modified)
    return Modified(
        primal_distribution(get_dist(d)), primal(get_effect(d)),
        get_link(d)
    )
end

# --- 2. AD-safe survival family for Modified --------------------------------

# The convolution kernels evaluate component CDFs through EpiAwareADTools'
# `*_ad_safe` helpers. `Modified`'s closed forms are simple functions of the
# BASE's log-survival, so routing through the base's `logccdf_ad_safe` makes a
# modified Gamma (or any base with AD-safe methods) differentiate wherever
# the base does, mirroring the structure of ConvolvedDistributions'
# SurvivalDistributions extension.

# Log link (proportional hazards): logS* = exp(effect) * logS.
function logccdf_ad_safe(d::_LogModified, x::Real)
    return exp(get_effect(d)) * logccdf_ad_safe(get_dist(d), x)
end

# Identity link (additive hazards): the extra hazard accrues from the
# support minimum `m`, so logS* = logS - effect * (x - m) above `m` and
# survival stays at one at or below it. A negative effect uses the clamped
# survival, which has no base-AD-safe closed form, so it falls back to the
# package's own (correct) `logccdf`.
function logccdf_ad_safe(d::_IdentityModified, x::Real)
    get_effect(d) < zero(get_effect(d)) && return Distributions.logccdf(d, x)
    inner = get_dist(d)
    m = minimum(inner)
    x <= m && return zero(float(typeof(x)))
    return logccdf_ad_safe(inner, x) - get_effect(d) * (x - m)
end

# The cdf/ccdf/logcdf variants the convolution paths call, all derived
# from the AD-safe log-survival exactly as the public `Modified` methods
# derive them from `logccdf`.
ccdf_ad_safe(d::Modified, x::Real) = exp(logccdf_ad_safe(d, x))
cdf_ad_safe(d::Modified, x::Real) = -expm1(logccdf_ad_safe(d, x))
logcdf_ad_safe(d::Modified, x::Real) = _log1mexp(logccdf_ad_safe(d, x))

# --- 3. Batched-evaluation traits --------------------------------------------

# A `Convolved` provides specialised whole-batch `logpdf`, `pdf` and `cdf`
# (one quadrature solve for the batch), so a modifier wrapping one should
# delegate vector observations in a single call rather than a scalar map.
# The remaining cdf-family functions have no batched `Convolved` methods, so
# they keep the default scalar-map path.
_has_batched_method(::typeof(Distributions.logpdf), ::Convolved) = true
_has_batched_method(::typeof(pdf), ::Convolved) = true
_has_batched_method(::typeof(cdf), ::Convolved) = true

end # module
