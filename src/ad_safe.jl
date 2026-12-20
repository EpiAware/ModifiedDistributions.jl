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
        primal_distribution(get_dist(d)), primal(get_effect(d)),
        get_link(d)
    )
end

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
