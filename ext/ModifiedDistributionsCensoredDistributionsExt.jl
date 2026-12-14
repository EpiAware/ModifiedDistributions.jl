# ModifiedDistributions × CensoredDistributions
#
# A likelihood weight scores the record, so it has to stay on the outside of a
# censored law. Censoring a `Weighted` law through its `cdf` would drop the
# weight, because the `cdf` and `pdf` of a `Weighted` are the base's. These
# methods push the weight outward instead:
# `primary_censored(weight(d, w), pe) == weight(primary_censored(d, pe), w)`,
# and likewise for `interval_censored` and `double_interval_censored`.
#
# Function owner: CensoredDistributions. Type owner of the dispatched argument:
# ModifiedDistributions. No piracy.
module ModifiedDistributionsCensoredDistributionsExt

import CensoredDistributions: primary_censored, interval_censored,
    double_interval_censored
using ModifiedDistributions: Weighted, get_dist, get_weight

# Rebuild the weight, with its (possibly missing) value, around a new inner law.
_reweight(d::Weighted, inner) = Weighted(inner, get_weight(d))

function primary_censored(d::Weighted, primary_event; kwargs...)
    return _reweight(d, primary_censored(get_dist(d), primary_event; kwargs...))
end
function primary_censored(d::Weighted; kwargs...)
    return _reweight(d, primary_censored(get_dist(d); kwargs...))
end

function interval_censored(d::Weighted, interval::Real)
    return _reweight(d, interval_censored(get_dist(d), interval))
end
function interval_censored(d::Weighted, boundaries::AbstractVector{<:Real})
    return _reweight(d, interval_censored(get_dist(d), boundaries))
end

function double_interval_censored(d::Weighted; kwargs...)
    return _reweight(d, double_interval_censored(get_dist(d); kwargs...))
end

end
