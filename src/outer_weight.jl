# A likelihood weight scores a record, so it stays outside every other modifier:
# `modify(weight(d, w), e)` is `weight(modify(d, e), w)`. Inside one, the
# weighted `logpdf` would be read as the log density of the delay.

_reweight(d::Weighted, law) = Weighted(law, d.weight)

affine(d::Weighted; kwargs...) = _reweight(d, affine(d.dist; kwargs...))
modify(d::Weighted, effect; kwargs...) =
    _reweight(d, modify(d.dist, effect; kwargs...))
tilt(d::Weighted, rate::Real) = _reweight(d, tilt(d.dist, rate))
thin(d::Weighted, p::Real) = _reweight(d, thin(d.dist, p))
thin(d::Weighted, p::Function) = _reweight(d, thin(d.dist, p))
function thin(
        d::Weighted, breaks::AbstractVector{<:Real},
        probabilities::AbstractVector{<:Real}
    )
    return _reweight(d, thin(d.dist, breaks, probabilities))
end
series_transform(d::Weighted, op) = _reweight(d, series_transform(d.dist, op))
cumulative(d::Weighted) = _reweight(d, cumulative(d.dist))
conditioned_on(d::Weighted, pred::Function; kwargs...) =
    _reweight(d, conditioned_on(d.dist, pred; kwargs...))
