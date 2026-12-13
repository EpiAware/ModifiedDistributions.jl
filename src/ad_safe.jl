# AD-safe hook family for the modifier wrappers.
#
# Function owner: the hooks (`primal_distribution`, `cdf_ad_safe`, ...) are
# owned by EpiAwareADTools; type owner is ModifiedDistributions, so extending
# them here is not piracy. Downstream convolution and composition code
# evaluates component CDFs through these hooks, so each wrapper routes through
# the inner distribution's hook and a wrapped Gamma (or any base with AD-safe
# methods) differentiates wherever the base does, whether the wrapper is a leaf,
# sits inside a composed chain, or inside a convolved sum.

# --- Primal reconstruction ---------------------------------------------------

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

# --- Transparent wrappers: forward to the inner distribution -----------------

# `Weighted` and `Transformed` (`thin`, `cumulative`, ...) share the inner
# distribution's cdf family unchanged, so their AD-safe hooks forward too.
for f in (:pdf_ad_safe, :cdf_ad_safe, :logcdf_ad_safe, :ccdf_ad_safe, :logccdf_ad_safe)
    @eval begin
        $f(d::Weighted, x::Real) = $f(get_dist(d), x)
        $f(d::Transformed, x::Real) = $f(get_dist(d), x)
    end
end

# --- Affine: evaluate the inner hook at the back-transformed point ----------

for f in (:cdf_ad_safe, :logcdf_ad_safe, :ccdf_ad_safe, :logccdf_ad_safe)
    @eval $f(d::Affine, y::Real) = $f(get_dist(d), _affine_inv(d, y))
end
function pdf_ad_safe(d::Affine, y::Real)
    return pdf_ad_safe(get_dist(d), _affine_inv(d, y)) / get_scale(d)
end

# --- Modified: AD-safe survival family --------------------------------------

# `Modified`'s closed forms are simple functions of the BASE's log-survival,
# so routing through the base's `logccdf_ad_safe` makes a modified Gamma (or any
# base with AD-safe methods) differentiate wherever the base does.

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

# The cdf/ccdf/logcdf variants, all derived from the AD-safe log-survival
# exactly as the public `Modified` methods derive them from `logccdf`.
ccdf_ad_safe(d::Modified, x::Real) = exp(logccdf_ad_safe(d, x))
cdf_ad_safe(d::Modified, x::Real) = -expm1(logccdf_ad_safe(d, x))
logcdf_ad_safe(d::Modified, x::Real) = _log1mexp(logccdf_ad_safe(d, x))
