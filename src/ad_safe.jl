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

# The root on plain numbers, and how fast the `cdf`, or minus the log survival,
# rises there. Both are constants to every backend: the Enzyme and Mooncake
# extensions mark this inactive, so no backend differentiates the search.
function _bracket_root(d, p::Real, tail::Symbol)
    x = cdf_bracket_quantile(d, p; tail)
    dp = primal_distribution(d)
    slope = tail === :lower ? pdf(dp, x) :
        exp(logpdf(dp, x) - logccdf(dp, x))
    return x, Float64(primal(slope))
end

function _bracketed_quantile(d, p::Real)
    q, slope = _bracket_root(d, p, :lower)
    _is_point_mass(d, q) && return _live_point(d, q)
    return _live_root(_cdf_miss, q, slope, d, p)
end
_cdf_miss(q, d, p) = p - cdf(d, q)

function _bracketed_invlogccdf(d, lp::Real)
    x, slope = _bracket_root(d, lp, :logccdf)
    _is_point_mass(d, x) && return _live_point(d, x)
    return _live_root(_logccdf_miss, x, slope, d, lp)
end
_logccdf_miss(x, d, lp) = logccdf(d, x) - lp

# At an end of the support a root has no slope to divide by, and is a constant.
# `miss` is not called there for its number type alone: Enzyme in reverse mode
# then returned a wrong value beside the right gradient.
function _live_root(miss, x, slope, d, p)
    isfinite(x) || return convert(_number_type(d, p), x)
    by = 0 < slope < Inf ? slope : oftype(slope, Inf)
    return root_with_derivatives(miss, x, by, d, p)
end

# One number type for every branch of a function, as Enzyme cannot take a choice
# of two.
_number_type(d, x) = float(promote_type(typeof(x), safe_partype(d)))
