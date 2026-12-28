# The densities for reading at the start of a law, as an integral over it does.
# The stock ones can have a `NaN` derivative there.
function logpdf_ad_safe(d::AbstractModifiedDistribution{Univariate}, x::Real)
    return _replayed(_logpdf_from_start, d, x)
end
function pdf_ad_safe(d::AbstractModifiedDistribution{Univariate}, x::Real)
    return _replayed(_pdf_from_start, d, x)
end
function _logpdf_from_start(d, x)
    primal(x) == primal(minimum(d)) || return logpdf(d, x)
    T = float(promote_type(safe_partype(d), typeof(x)))
    here = logpdf(primal_distribution(d), primal(x))
    return here == -Inf ? T(-Inf) : logpdf(d, _just_inside(d, x, here))
end
function _pdf_from_start(d, x)
    primal(x) == primal(minimum(d)) || return pdf(d, x)
    T = float(promote_type(safe_partype(d), typeof(x)))
    here = logpdf(primal_distribution(d), primal(x))
    return here == -Inf ? zero(T) : pdf(d, _just_inside(d, x, here))
end

# A `Gamma` or a `Weibull` with a shape of one has a density at zero, but its
# formula takes the log of zero. The density a hair from there is the same.
function _just_inside(d, x, here)
    moves = iszero(primal(x)) && isfinite(here) &&
        _value_support(typeof(d)) === Continuous && !_is_point_mass(d, x) &&
        !_starts_empty(get_dist_recursive(d), x)
    return moves ? x + floatmin(typeof(float(primal(x)))) : x
end

# Differentiable inversion of a bracketed root.

# The bracketed root on primal values. It is a constant to every backend:
# ForwardDiff and ReverseDiff see primals, and the Enzyme and Mooncake
# extensions mark it inactive, so no backend differentiates the bracketing loop.
_bracket_root(d, p::Real, tail::Symbol) = cdf_bracket_quantile(d, p; tail)

function _bracketed_quantile(d, p::Real)
    q = _bracket_root(d, p, :lower)
    _is_point_mass(d, q) && return _live_point(d, q)
    return _live_root(_level_miss, q, pdf(d, q), d, p)
end
_level_miss(q, d, p) = p - cdf(d, q)

# The slope of the log survival is minus the hazard.
function _bracketed_invlogccdf(d, lp::Real)
    x = _bracket_root(d, lp, :logccdf)
    _is_point_mass(d, x) && return _live_point(d, x)
    hazard = exp(logpdf(d, x) - logccdf(d, x))
    return _live_root(_survival_miss, x, hazard, d, lp)
end
_survival_miss(x, d, lp) = logccdf(d, x) - lp

# At an edge of the support the slope can be zero or not finite, and the root
# is that edge.
function _live_root(miss::F, q, slope, d, level) where {F}
    fall = primal(slope)
    isfinite(fall) && fall > 0 || return q + zero(miss(q, d, level))
    return root_with_derivatives(miss, q, fall, d, level)
end
