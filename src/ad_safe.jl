# AD-safe primal reconstruction for the modifier wrappers.
#
# Function owner: `primal_distribution` is owned by EpiAwareADTools; type owner
# is ModifiedDistributions, so extending it here is not piracy. The cdf-family
# hooks (`cdf_ad_safe`, ...) need no wrapper methods: EpiAwareADTools' generic
# fallback calls the wrapper's public method, and each wrapper's public
# cdf-family method routes through the inner distribution's hook, so a wrapped
# Gamma (or any base with AD-safe methods) differentiates wherever the base
# does, whether the wrapper is a leaf, inside a composed chain, or inside a
# convolved sum.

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
        primal_distribution(get_dist(d)), _primal_effect(get_effect(d)),
        get_link(d)
    )
end

_primal_effect(effect::Function) = u -> primal(effect(u))
_primal_effect(effect) = primal(effect)

# A tilt moves quantiles, so it rebuilds around the primal inner distribution
# and rate.
function primal_distribution(d::ConditionedOn)
    prob = d.prob isa Real ? primal(d.prob) : d.prob
    return ConditionedOn(
        primal_distribution(get_dist(d)), d.pred, prob, d.max_tries
    )
end

function primal_distribution(d::Tilted)
    return Tilted(primal_distribution(get_dist(d)), primal(d.rate))
end

# A time-varying thin moves quantiles through its detection probability, so it
# rebuilds around the primal inner distribution and a primal probability.
function primal_distribution(d::TimeThinned)
    prob = d.prob
    return TimeThinned(primal_distribution(get_dist(d)), t -> primal(prob(t)))
end

# --- Differentiable inversion of a bracketed root ---------------------------

# The bracketed root on primal values. It is a constant to every backend:
# ForwardDiff and ReverseDiff see primals, and the Enzyme and Mooncake
# extensions mark it inactive, so no backend differentiates the bracketing
# loop. The Newton step below supplies the derivative.
_bracket_root(d, p::Real, tail::Symbol) = cdf_bracket_quantile(d, p; tail)

# `cdf_bracket_quantile` returns a constant, so a quantile taken from it alone
# has a zero derivative. One Newton step from the bracketed root restores the
# derivative by the implicit-function theorem: at the root `cdf(d, q) - p` is
# zero in value but carries the parameters' derivative, and the step divides
# it by the density. Where the density is zero or not finite (a support edge)
# the bracketed root is returned unchanged.
function _bracketed_quantile(d, p::Real)
    q = _bracket_root(d, p, :lower)
    _is_point_mass(d, q) && return _live_point(d, q)
    residual(x) = cdf(d, x) - p
    return _newton_step(residual, q, residual(q), pdf(d, q))
end

# The same step for an inverse log-survival: the slope of `logccdf` is the
# negative hazard, `-exp(logpdf - logccdf)`.
function _bracketed_invlogccdf(d, lp::Real)
    x = _bracket_root(d, lp, :logccdf)
    _is_point_mass(d, x) && return _live_point(d, x)
    residual(x) = logccdf(d, x) - lp
    slope = -exp(logpdf(d, x) - logccdf(d, x))
    return _newton_step(residual, x, residual(x), slope)
end

function _newton_step(residual, x, r, slope)
    r_p, slope_p = primal(r), primal(slope)
    step_p = r_p / slope_p
    usable = isfinite(r_p) && isfinite(slope_p) && !iszero(slope_p) &&
        isfinite(step_p)
    # Between two separate peaks the slope is nearly zero, and a long step from
    # rounding error can land far from the root.
    if usable && abs(step_p) > 0.01 * abs(x)
        usable = abs(primal(residual(x - step_p))) <= abs(r_p)
    end
    return x - (usable ? r / slope : zero(r / one(slope)))
end
