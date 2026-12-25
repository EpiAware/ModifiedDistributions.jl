# Snippets used by more than one test file. A test item in any file can name
# them in its `setup`.
@testsnippet BaseDistFixture begin
    using Distributions

    base_dist() = LogNormal(1.5, 0.5)
end

# A law that counts how often it is scored a point at a time and how often it
# is handed a whole batch.
@testsnippet SpyDistFixture begin
    using ModifiedDistributions, Distributions

    struct SpyDist{D} <: ContinuousUnivariateDistribution
        dist::D
        nscalar::Base.RefValue{Int}
        nvector::Base.RefValue{Int}
    end
    SpyDist(d) = SpyDist(d, Ref(0), Ref(0))
    Distributions.maximum(d::SpyDist) = maximum(d.dist)
    for f in (:pdf, :logpdf, :cdf, :logcdf, :ccdf, :logccdf)
        @eval function Distributions.$f(d::SpyDist, x::Real)
            d.nscalar[] += 1
            return Distributions.$f(d.dist, x)
        end
        @eval function Distributions.$f(
                d::SpyDist, x::AbstractVector{<:Real}
            )
            d.nvector[] += 1
            return map(Base.Fix1(Distributions.$f, d.dist), x)
        end
        @eval function ModifiedDistributions._has_batched_method(
                ::typeof(Distributions.$f), ::SpyDist
            )
            return true
        end
    end
end
