# Continuous laws with a point mass at an end of their support, as `censored`
# gives. The `pdf` at such a point is the mass there, as in Distributions.

# The places of the point masses of a law. It is an empty tuple for a law with a
# density alone, so such a law pays nothing for the checks below.
_point_places(dist) = ()
function _point_places(
        dist::Distributions.Censored{
            <:Distributions.ContinuousUnivariateDistribution,
        }
    )
    return (_place(dist.lower)..., _place(dist.upper)...)
end
_place(::Nothing) = ()
_place(bound::Real) = (bound,)
_point_places(dist::Distributions.Truncated) = _point_places(dist.untruncated)
_point_places(dist::Distributions.AffineDistribution) =
    map(at -> dist.μ + dist.σ * at, _point_places(dist.ρ))
_point_places(d::Affine) =
    map(at -> d.scale * at + d.shift, _point_places(d.dist))
_point_places(d::AbstractModifiedDistribution) = _point_places(get_dist(d))

_is_point_mass(dist, x) =
    any(at -> primal(at) == primal(x), _point_places(dist))

# Whether nothing has happened by `x`, for a support that starts at `m`.
_before_start(dist, x, m) = x < m || (x == m && !_is_point_mass(dist, m))

# The log of a mass is that of the survival it takes away.
function _point_logpdf(d, x)
    return _logsub(logccdf(d, _just_before(d, primal(x))), logccdf(d, x))
end

# A value below `x` that `dist` does not read as `x`. An affine law reads values
# within rounding of a point mass as that point.
_just_before(dist, x) = prevfloat(float(x))
_just_before(dist::Distributions.Truncated, x) =
    _just_before(dist.untruncated, x)
_just_before(d::AbstractModifiedDistribution, x) = _just_before(get_dist(d), x)
function _just_before(d::Affine, x)
    scale, shift = primal(d.scale), primal(d.shift)
    inner = primal(_affine_inv(d, x))
    step = scale * (inner - _just_before(d.dist, inner))
    return x - max(step, 8 * eps(float(abs(x) + abs(shift))))
end
_logsub(a, b) = a + log(-expm1(b - a))

# The live value of the point mass that a plain value `x` names.
function _live_point(dist, x)
    for at in _point_places(dist)
        primal(at) == x && return at
    end
    return x
end

# Whether a mass at the upper end takes all the survival there was. Works on
# primal values, because a log survival of `-Inf` has no derivative.
function _none_left(dist, x)
    isempty(_point_places(dist)) && return false
    hi = primal(maximum(dist))
    primal(x) >= hi && _is_point_mass(dist, hi) || return false
    _may_not_occur(typeof(dist)) || return true
    return !is_defective(primal_distribution(dist))
end

# What a mass at the upper end takes off the log survival by `x`.
function _end_logccdf(dist, x)
    isempty(_point_places(dist)) && return zero(float(typeof(x)))
    _none_left(dist, x) && return oftype(float(x), -Inf)
    hi = maximum(dist)
    x >= hi && _is_point_mass(dist, hi) || return zero(float(typeof(x)))
    return logccdf_ad_safe(dist, hi) -
        logccdf_ad_safe(dist, _just_before(dist, primal(hi)))
end

# The end `t` of a range of integration, moved off a point mass towards `other`,
# so that the density there is not read as the mass.
function _off_point_mass(dist, t, other)
    _is_point_mass(dist, t) || return t
    step = t - _just_before(dist, t)
    return t < other ? t + step : t - step
end

# The weighted sum over the point masses in `(lo, hi]`, or `[lo, hi]` where the
# range starts with the support.
function _weighted_points(dist, w, lo, hi, from_start)
    total = zero(float(lo) * one(safe_partype(dist)))
    for at in _point_places(dist)
        after = from_start ? primal(at) >= primal(lo) : primal(at) > primal(lo)
        after && primal(at) <= primal(hi) || continue
        total += _weight(w, at) * pdf(dist, at)
    end
    return total
end
