# A likelihood weight scores a record, so it stays outside every other modifier:
# `modify(weight(d, w), e)` is `weight(modify(d, e), w)`. Inside one, the
# weighted `logpdf` would be read as the log density of the delay.

_reweight(d::Weighted, law) = Weighted(law, d.weight)

# The keywords are named and `affine` is written out for the sake of Enzyme
# forward (see `affine`).
@inline function affine(d::Weighted; scale::Real = 1, shift::Real = 0)
    s, h = promote(float(scale), float(shift))
    return Weighted(Affine(d.dist, s, h), d.weight)
end
@inline modify(d::Weighted, effect; link = log) =
    _reweight(d, modify(d.dist, effect; link))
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
@inline function conditioned_on(
        d::Weighted, pred::Function; prob = nothing, max_tries::Integer = 1000
    )
    return _reweight(d, conditioned_on(d.dist, pred; prob, max_tries))
end

# The wrappers of Distributions read the `logpdf` as the log density too. The
# method for bounds of one type settles an ambiguity with Distributions.
for wrap in (:truncated, :censored)
    @eval begin
        Distributions.$wrap(d::Weighted, l::T, u::T) where {T <: Real} =
            _reweight(d, Distributions.$wrap(d.dist, l, u))
        Distributions.$wrap(d::Weighted, l::Real, u::Real) =
            _reweight(d, Distributions.$wrap(d.dist, l, u))
        Distributions.$wrap(d::Weighted, l::Real, ::Nothing) =
            _reweight(d, Distributions.$wrap(d.dist, l, nothing))
        Distributions.$wrap(d::Weighted, ::Nothing, u::Real) =
            _reweight(d, Distributions.$wrap(d.dist, nothing, u))
    end
end
# Distributions writes subtraction, negation and division with these two.
Base.:+(d::Weighted, x::Real) = _reweight(d, d.dist + x)
Base.:*(x::Real, d::Weighted) = _reweight(d, x * d.dist)

# A weight on one part of a law has no meaning.
# ConvolvedDistributions refuses a part of a sum or difference that has one.
has_weight(::Weighted) = true
function MixtureModel(
        parts::Vector{C}, prior::Categorical
    ) where {C <: AbstractModifiedDistribution}
    foreach(_check_unweighted, parts)
    return invoke(
        MixtureModel, Tuple{Vector{<:Distribution}, Categorical}, parts, prior
    )
end
OrderStatistic(::Weighted, ::Int, ::Int; kwargs...) = _throw_weighted_inside()
JointOrderStatistics(
    ::Weighted{<:Any, <:Any, Continuous}, ::Int,
    ::Union{AbstractVector{Int}, Tuple{Int, Vararg{Int}}}; kwargs...
) = _throw_weighted_inside()
