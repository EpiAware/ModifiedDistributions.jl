# A weight multiplies the log density of a record and changes nothing else.

@testsnippet MaybeWeighted begin
    using Distributions

    weighted(d, w::Real) = weight(d, w)
    weighted(d, ::Missing) = weight(d)
end

@testitem "a weight leaves everything but the log density alone" setup = [
    MaybeWeighted,
] begin
    using Random
    using Distributions: value_support
    using ModifiedDistributions: Weighted

    bases = (
        Normal(2.0, 1.0), Gamma(2.0, 1.5), Poisson(4.0),
        truncated(Normal(), -2, 2),
        affine(LogNormal(2.0, 0.5); scale = 2.0, shift = 1.0),
    )
    for base in bases, w in (2.5, 5, 2.5f0, 0.0, missing)
        d = weighted(base, w)
        @test d isa Weighted
        @test (d.dist, d.weight) === (base, w)
        @test isequal(params(d), (params(base)..., w))
        @test value_support(typeof(d)) === value_support(typeof(base))
        @test eltype(d) == eltype(base)
        for f in (minimum, maximum, mean, var, std, median)
            @test f(d) == f(base)
        end
        for x in (1, 3), f in (pdf, cdf, logcdf, ccdf, logccdf, insupport)
            @test f(d, x) ≈ f(base, x)
        end
        @test quantile(d, 0.5) ≈ quantile(base, 0.5)
        @test rand(Xoshiro(1), d) == rand(Xoshiro(1), base)
        @test rand(Xoshiro(1), d, 4) == rand(Xoshiro(1), base, 4)
    end
    gamma = Gamma(2.0, 1.5)
    for f in (mode, skewness, kurtosis, entropy, sampler)
        @test f(weight(gamma, 7.0)) === f(gamma)
    end
    @test ismissing(weight(gamma).weight)
    @test_throws "weight must be non-negative" weight(gamma, -1.0)
end

@testitem "a weight multiplies the log density of one record" setup = [
    MaybeWeighted,
] begin
    # A weight on the law and one on the record multiply. A missing one is left
    # out, and a zero one, or none at all, rules the record out.
    base, x = Normal(2.0, 1.0), 2.5
    for own in (3.0, 3, 0.0, missing), given in (nothing, 2.0, 2, 0.0)
        d = weighted(base, own)
        record = given === nothing ? x : (value = x, weight = given)
        weights = filter(!ismissing, [own, something(given, missing)])
        total = isempty(weights) ? 0.0 : prod(weights)
        expected = total > 0 ? total * logpdf(base, x) : -Inf
        @test logpdf(d, record) ≈ expected
        @test logpdf(d, record) isa Float64
        given === nothing || @test loglikelihood(d, record) ≈ expected
    end
end

@testitem "a weighted law scores a vector point by point" setup = [
    MaybeWeighted,
] begin
    base, xs = Normal(2.0, 1.0), [1.9, 2.1, 2.3]
    for (w, expected) in (
            (2.5, 2.5 .* logpdf.(base, xs)), (missing, fill(-Inf, 3)),
            (0.0, fill(-Inf, 3)),
        )
        @test logpdf(weighted(base, w), xs) ≈ expected
        @test logpdf(weighted(base, w), xs) isa Vector{Float64}
    end
    # Values with their weights are one score.
    records = (values = xs, weights = [3, 2, 4])
    total = sum(records.weights .* logpdf.(base, xs))
    @test loglikelihood(weight(base, 2.0), records) ≈ 2 * total
    @test loglikelihood(weight(base), records) ≈ total
end

@testitem "a product of weighted laws is one score" setup = [
    MaybeWeighted,
] begin
    using ModifiedDistributions: Weighted

    same = fill(Normal(2.0, 1.0), 3)
    different = [LogNormal(1.5, 0.5), LogNormal(1.0, 0.7), Gamma(2.0, 1.5)]
    # Continuous and discrete parts together are not a `Product`.
    mixed = [Normal(2.0, 1.0), Poisson(2.0), Poisson(3.0)]
    xs = [2, 3, 4]
    for bases in (same, different, mixed),
            own in ([2.0, 3.0, 1.0], fill(missing, 3), [2.0, missing, 3.0])

        d = product_distribution(weighted.(bases, own))
        @test (d isa Product) == (bases !== mixed)
        @test length(d) == 3
        each = logpdf.(bases, xs)
        given = [1.0, 2.0, 0.5]
        records = (values = xs, weights = given)
        expected = sum(coalesce.(own, 1.0) .* given .* each)
        @test logpdf(d, records) ≈ expected
        @test loglikelihood(d, records) ≈ expected
        # A part with no weight, or a zero one, rules the whole out.
        @test logpdf(d, xs) ≈ (any(ismissing, own) ? -Inf : sum(own .* each))
        @test logpdf(d, xs) isa Float64
        @test logpdf(d, (values = xs, weights = [1.0, 0.0, 1.0])) == -Inf
    end
    zero_part = product_distribution(weight.(same, [2.0, 0.0, 1.0]))
    @test logpdf(zero_part, xs) == -Inf
    # A vector of weights on one law is the product of the weighted laws.
    d = weight(first(same), [2.0, 3.0, 1.0])
    @test d isa Product
    @test all(part -> part isa Weighted && part.dist === first(same), d.v)
    @test [part.weight for part in d.v] == [2.0, 3.0, 1.0]
end

@testitem "how weights combine" begin
    using ModifiedDistributions: combine_weights

    @test ismissing(combine_weights(missing, missing))
    for (own, given, expected) in (
            (3.0, missing, 3.0), (missing, 2.0, 2.0), (3.0, 2.0, 6.0),
            (0, 5.0, 0), ([2.0, 3.0], [1.0, 2.0], [2.0, 6.0]),
            ([2.0, 3.0], missing, [2.0, 3.0]), ([2.0, 3.0], 2.0, [4.0, 6.0]),
            ([2.0, missing], 5.0, [10.0, 5.0]),
        )
        @test combine_weights(own, given) == expected
    end
end

@testitem "a batched log density of the base is used once" begin
    using Distributions

    # A spy base distribution counting scalar vs batched logpdf calls. When
    # the base declares a specialised batched logpdf, a vector observation
    # must reach it as one batched call, never as a per-point fan-out.
    struct SpyDist <: ContinuousUnivariateDistribution
        dist::Normal{Float64}
        nscalar::Base.RefValue{Int}
        nvector::Base.RefValue{Int}
    end
    SpyDist() = SpyDist(Normal(2.0, 1.0), Ref(0), Ref(0))
    function Distributions.logpdf(d::SpyDist, x::Real)
        d.nscalar[] += 1
        return logpdf(d.dist, x)
    end
    function Distributions.logpdf(d::SpyDist, x::AbstractVector{<:Real})
        d.nvector[] += 1
        return map(Base.Fix1(logpdf, d.dist), x)
    end
    function ModifiedDistributions._has_batched_method(
            ::typeof(Distributions.logpdf), ::SpyDist
        )
        return true
    end

    spy = SpyDist()
    wd = weight(spy, 2.0)
    logpdf(wd, [1.9, 2.1, 2.3])
    @test spy.nscalar[] == 0
    @test spy.nvector[] == 1
end

@testitem "a ruled out product keeps the number type of a gradient" begin
    using Distributions
    using ForwardDiff: ForwardDiff, Dual

    # The missing/zero-weight sentinel is seeded from the base logpdfs, so
    # the branch returns a Dual rather than a plain Float64.
    μ = Dual(0.5, 1.0)
    zero_w = logpdf(
        product_distribution(
            weight.([Normal(μ, 1.0), Normal(μ, 2.0)], [2.0, 0.0])
        ),
        [0.1, 0.2]
    )
    @test zero_w isa Dual
    @test ForwardDiff.value(zero_w) == -Inf

    mixed = product_distribution(weight.([Normal(μ, 1.0), Poisson(2.0)]))
    missing_w = logpdf(mixed, (values = [0.1, 2], weights = [2, 0]))
    @test missing_w isa Dual
    @test ForwardDiff.value(missing_w) == -Inf

    # The finite path differentiates through the mixed product.
    grad = ForwardDiff.derivative(
        m -> logpdf(
            product_distribution(weight.([Normal(m, 1.0), Poisson(2.0)])),
            (values = [0.1, 2], weights = [2, 3])
        ), 0.5
    )
    @test grad ≈ 2 * (0.1 - 0.5)
end

@testitem "values, weights and components must match in number" begin
    using Distributions

    pair = product_distribution(weight.([Normal(), Normal()], [1.0, 2.0]))
    @test_throws DimensionMismatch logpdf(pair, [0.0, 0.0, 100.0])
    one = weight(Normal(), 1.0)
    @test_throws DimensionMismatch loglikelihood(
        one, (values = [0.0, 1.0, 2.0], weights = [1.0])
    )
    @test_throws DimensionMismatch loglikelihood(
        pair, (values = [0.0, 1.0], weights = [1.0])
    )
end

@testitem "a weight stays outside every other modifier" begin
    using Distributions

    g = Gamma(2.0, 1.0)
    curve(t) = 0.3 * exp(-t)
    modifiers = (
        d -> affine(d; scale = 2.0, shift = 0.5),
        d -> modify(d, 0.5),
        d -> modify(d, 0.5; link = identity),
        d -> modify(d, curve),
        d -> gate(d, 0.5, 3.0),
        d -> thin(d, 0.6),
        d -> thin(d, curve),
        d -> thin(d, [1.0], [0.9, 0.4]),
        d -> tilt(modify(d, 0.2), -0.3),
        d -> modify(thin(d, 0.5), 0.5),
        d -> conditioned_on(d, x -> x > 0.5; prob = b -> ccdf(b, 0.5)),
    )
    for change in modifiers
        plain, weighted = change(g), change(weight(g, 3.0))
        # Three identical records, and the same law.
        @test logpdf(weighted, 1.7) ≈ 3 * logpdf(plain, 1.7)
        @test pdf(weighted, 1.7) ≈ pdf(plain, 1.7)
        @test get_dist(weighted) == plain ||
            typeof(get_dist(weighted)) === typeof(plain)
        # A weight given with the record works too.
        later = change(weight(g))
        @test logpdf(later, (value = 1.7, weight = 3.0)) ≈
            3 * logpdf(plain, 1.7)
    end
    counts = modify(weight(Poisson(2.0), 3.0), fill(0.1, 6); link = log)
    @test logpdf(counts, 1) ≈
        3 * logpdf(modify(Poisson(2.0), fill(0.1, 6); link = log), 1)
    @test logpdf(cumulative(weight(g, 3.0)), 1.7) ≈ 3 * logpdf(g, 1.7)

    @test_throws "weight the result" ModifiedDistributions.Affine(
        weight(g, 3.0), 2.0, 0.0
    )
end

@testitem "a weight stays outside the wrappers of Distributions" begin
    using ConvolvedDistributions, Distributions

    g = Gamma(2.0, 1.0)
    w = weight(g, 3.0)
    for change in (
            d -> truncated(d, 0.5, 4.0), d -> truncated(d, 0, 4.0),
            d -> truncated(d; lower = 0.5), d -> truncated(d; upper = 4.0),
            d -> censored(d, 0.5, 4.0), d -> censored(d; upper = 4.0),
            d -> censored(d; lower = 0.5),
            d -> 2.0 * d, d -> d / 0.5, d -> d + 1.0, d -> 1.0 + d,
            d -> d - 1.0, d -> -d + 5.0,
        )
        plain, weighted = change(g), change(w)
        @test weighted isa ModifiedDistributions.Weighted
        @test logpdf(weighted, 1.3) ≈ 3 * logpdf(plain, 1.3)
        @test pdf(weighted, 1.3) ≈ pdf(plain, 1.3)
    end
    @test truncated(w) === w
    @test truncated(weight(g), 0.5, 4.0) ==
        weight(truncated(g, 0.5, 4.0))

    # A weight on one part of a law has no meaning.
    @test_throws "weight the result" MixtureModel([w, w], [0.4, 0.6])
    @test_throws "weight the result" MixtureModel([w, w])
    @test_throws "weight the result" MixtureModel([w, modify(g, 0.1)])
    modified = [modify(g, 0.1), affine(g; scale = 2.0)]
    @test pdf(MixtureModel(modified, [0.4, 0.6]), 1.3) ≈
        0.4 * pdf(modified[1], 1.3) + 0.6 * pdf(modified[2], 1.3)
    @test_throws "weight the result" OrderStatistic(w, 3, 2)
    for combine in (convolved, difference)
        @test_throws ArgumentError combine(w, Exponential(1.0))
        @test_throws ArgumentError combine(g, affine(w; scale = 2.0))
        @test combine(modify(g, 0.1), g) isa Distribution
    end
    @test_throws "weight the result" JointOrderStatistics(w, 3)
end
