# `censored(d; upper)` of a law that may never happen: an event that has not
# happened by the limit is recorded as the limit, and so is one that never does.
# Distributions scores it that way, but reads a draw or a quantile of `d` that
# need not exist.
const _LimitedModified = Distributions.Censored{
    D, S, T, TL, T,
} where {
    D <: AbstractModifiedDistribution, S <: ValueSupport, T <: Real,
    TL <: Union{T, Nothing},
}
const _UnlimitedModified{D} = Distributions.Censored{
    D, S, T, TL, Nothing,
} where {S <: ValueSupport, T <: Real, TL <: Union{T, Nothing}}

function Base.rand(rng::AbstractRNG, d::_LimitedModified)
    x = rand(rng, d.uncensored)
    return _to_limits(ismissing(x) ? d.upper : x, d.lower, d.upper)
end

# Which side of the limit a level falls on changes with the parameters.
quantile(d::_LimitedModified, p::Real) = _replayed(_limited_quantile, d, p)
function _limited_quantile(d, p)
    0 <= p <= 1 || throw(DomainError(p, "a quantile level is in [0, 1]"))
    x = p > cdf(d.uncensored, d.upper) ? d.upper : quantile(d.uncensored, p)
    return _to_limits(x, d.lower, d.upper)
end
Distributions.median(d::_LimitedModified) = quantile(d, 1 // 2)

_to_limits(x, ::Nothing, upper) = min(x, upper)
_to_limits(x, lower, upper) = clamp(x, lower, upper)

# With no upper limit the event may still never happen.
function occurrence_probability(
        d::_UnlimitedModified{<:AbstractModifiedDistribution}
    )
    return occurrence_probability(d.uncensored)
end
_may_not_occur(
    ::Type{<:_UnlimitedModified{D}}
) where {D <: AbstractModifiedDistribution} = _may_not_occur(D)
