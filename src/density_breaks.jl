# Where the density of a law jumps or has a corner, for the quadrature of a sum
# in ConvolvedDistributions. The ends of the support are not listed.

# A layer keeps the breaks of the law it wraps.
density_breaks(d::AbstractModifiedDistribution) = density_breaks(get_dist(d))
density_breaks(d::Affine) =
    map(x -> d.scale * x + d.shift, density_breaks(d.dist))

# The density jumps where a step changes value. The breaks are live, because
# moving a jump moves the integral across it.
function _with_steps(d, breaks, values)
    lo, hi = primal(minimum(d.dist)), primal(maximum(d.dist))
    inner = density_breaks(d.dist)
    places = collect(promote_type(eltype(breaks), eltype(inner)), inner)
    for i in eachindex(breaks)
        lo < primal(breaks[i]) < hi || continue
        values[i] == values[i + 1] || push!(places, breaks[i])
    end
    return places
end
density_breaks(d::_PiecewiseModified) =
    _with_steps(d, d.effect.breaks, d.effect.multipliers)
density_breaks(d::_PiecewiseThinned) =
    _with_steps(d, d.prob.breaks, d.prob.probabilities)

# There is a corner where an effect takes the hazard down to zero. The density
# is continuous there, so plain values do.
function density_breaks(d::Union{_IdentityModified, _NumericModified})
    breaks = density_breaks(d.dist)
    _can_clamp(d) || return breaks
    return vcat(_clamp_points(d), breaks...)
end
_can_clamp(d::_IdentityModified) = d.effect < zero(d.effect)
_can_clamp(d::_NumericModified) = d.link !== LogLink

# The corners up to a deep quantile of the base. One further out has next to no
# density beside it.
function _clamp_points(d)
    d_p = primal_distribution(d)
    base = get_dist(d_p)
    lo, hi = promote(float(minimum(base)), float(maximum(base)))
    top = oftype(hi, _event_quantile(base, 1 - 1.0e-8))
    return _clamp_knots(d_p, lo, min(hi, top))
end
