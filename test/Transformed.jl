@testitem "thin, cumulative and series_transform construction" setup = [
    BaseDistFixture,
] begin
    using ConvolvedDistributions: get_dist_recursive
    using Distributions: value_support

    inner = base_dist()
    thinned = thin(inner, 0.3)
    accumulated = cumulative(inner)
    @test thinned.op isa ModifiedDistributions.ThinOp
    @test thinned.op.factor == 0.3
    @test params(thinned) == (params(inner)..., 0.3)
    @test accumulated.op isa ModifiedDistributions.CumulativeOp
    @test params(accumulated) == params(inner)
    for d in (thinned, accumulated, series_transform(inner, s -> 2.0 .* s))
        @test d isa ModifiedDistributions.Transformed
        @test get_dist(d) === get_dist_recursive(d) === inner
        @test eltype(d) === Float64
    end

    # The thinning probability is in [0, 1].
    for p in (-0.1, 1.5)
        @test_throws "probability must be in [0, 1]; got $p" thin(inner, p)
    end
    for p in (0.0, 1.0)
        @test thin(inner, p).op.factor == p
    end

    # The wrapped law sets whether the result is continuous or discrete, so
    # another modifier accepts it.
    for wrap in (d -> thin(d, 0.3), cumulative)
        @test value_support(typeof(wrap(inner))) === Continuous
        @test value_support(typeof(wrap(Poisson(3.0)))) === Discrete
    end
    nested = modify(thinned, 0.5)
    @test nested isa ModifiedDistributions.Modified
    @test value_support(typeof(nested)) === Continuous
end

@testitem "cumulative and series_transform leave the law as it is" setup = [
    BaseDistFixture,
] begin
    using Random

    inner = base_dist()
    for d in (cumulative(inner), series_transform(inner, s -> 0.5 .* s))
        for x in (0.5, 1.0, 2.0, 4.0)
            for f in (logpdf, cdf, logcdf, ccdf, logccdf)
                @test f(d, x) == f(inner, x)
            end
            @test pdf(d, x) ≈ pdf(inner, x) rtol = 1.0e-14
        end
        @test quantile(d, 0.4) == quantile(inner, 0.4)
        for f in (
                minimum, maximum, mean, var, std, median, mode, skewness,
                kurtosis, entropy,
            )
            @test f(d) == f(inner)
        end
        @test rand(Xoshiro(7), d) == rand(Xoshiro(7), inner)
        @test rand(Xoshiro(7), d, 5) == rand(Xoshiro(7), inner, 5)
        @test rand(Xoshiro(7), sampler(d), 5) ==
            rand(Xoshiro(7), sampler(inner), 5)
        @test rand(Xoshiro(7), d, 5) isa Vector{Float64}
    end
end

@testitem "thin gives a law of an event that may never happen" setup = [
    BaseDistFixture,
] begin
    inner = base_dist()
    p = 0.3
    d = thin(inner, p)

    # The density and cdf scale by p, so the survival is 1 - p F.
    for x in (0.5, 1.0, 2.0, 4.0)
        @test pdf(d, x) ≈ p * pdf(inner, x)
        @test logpdf(d, x) ≈ log(p) + logpdf(inner, x)
        @test cdf(d, x) ≈ p * cdf(inner, x)
        @test logcdf(d, x) ≈ log(p) + logcdf(inner, x)
        @test ccdf(d, x) ≈ 1 - p * cdf(inner, x)
        @test logccdf(d, x) ≈ log(1 - p * cdf(inner, x))
    end
    @test cdf(d, Inf) == p

    # The quantile exists up to the mass.
    @test quantile(d, 0.1) ≈ quantile(inner, 0.1 / p)
    @test_throws "never reached" quantile(d, 0.5)
    for lp in (-0.05, -0.2)
        @test logccdf(d, invlogccdf(d, lp)) ≈ lp
    end
    @test_throws "never reached" invlogccdf(d, log1p(-p))
    @test invlogccdf(thin(inner, 1.0), -1.0) == invlogccdf(inner, -1.0)

    # The statistics are those of the event given that it occurs.
    @test mean(d) == mean(inner)
    @test minimum(d) == minimum(inner)
end

@testitem "the mass of a thinned law" begin
    using Distributions

    base = Gamma(2.0, 1.0)
    gated = gate(base, 1.0, 5.0)
    thinned = thin(base, 0.4)
    # Wrappers keep the mass of the law they wrap, and thins multiply.
    for (d, mass) in (
            (thinned, 0.4), (affine(thinned; scale = 2.0), 0.4),
            (weight(thinned, 2.0), 0.4), (cumulative(thinned), 0.4),
            (thin(thin(base, 0.5), 0.6), 0.3),
            (thin(gated, 0.5), 0.5 * occurrence_probability(gated)),
        )
        @test is_defective(d)
        @test occurrence_probability(d) ≈ mass
    end
    for d in (base, thin(base, 1.0), affine(thin(base, 1.0); scale = 2.0))
        @test !is_defective(d)
    end
end

@testitem "every way of sampling a thinned law respects the thinning" begin
    using Distributions, Random

    d = thin(Exponential(1.0), 0.3)
    n = 20_000
    for law in (d, sampler(d))
        xs = rand(Xoshiro(1), law, n)
        @test count(ismissing, xs) / n ≈ 0.7 atol = 0.02
        @test all(isfinite, skipmissing(xs))
    end
    @test eltype(rand(Xoshiro(1), d, 3)) == Union{Missing, Float64}
    @test any(ismissing, [rand(Xoshiro(i), d) for i in 1:20])

    # A `Float64` array cannot hold a draw that never happened.
    @test_throws MethodError rand!(Xoshiro(1), d, zeros(100))
    certain = thin(Exponential(1.0), 1.0)
    @test rand(Xoshiro(1), certain, 3) isa Vector{Float64}
    @test rand!(Xoshiro(1), certain, zeros(100)) isa Vector{Float64}
end

@testitem "forward transforms score a batch as they score each point" setup = [
    SpyDistFixture,
] begin
    inner = Gamma(2.0, 1.0)
    xs = [0.5, 1.0, 2.5]
    functions = (logpdf, pdf, cdf, logcdf, ccdf, logccdf)
    for d in (
                thin(inner, 0.3), cumulative(inner),
                series_transform(inner, s -> 2.0 .* s),
            ), f in functions

        batched = f(d, xs)
        @test batched ≈ map(x -> f(d, x), xs)
        @test batched isa Vector{Float64}
    end

    # A law with its own method for a batch gets the batch whole.
    spy = SpyDist(inner)
    d = thin(spy, 0.3)
    foreach(f -> f(d, xs), functions)
    @test spy.nscalar[] == 0
    @test spy.nvector[] == 6
end

@testitem "forward transforms apply to a series in order" begin
    using Distributions
    using ModifiedDistributions: _apply_forward_ops, _peel_forward

    base = Gamma(2.0, 1.0)
    series = [1.0, 2.0, 3.0, 4.0]
    for (d, expected) in (
            (base, series), (thin(base, 0.5), 0.5 .* series),
            (cumulative(base), cumsum(series)),
            (cumulative(thin(base, 0.5)), cumsum(0.5 .* series)),
            (
                series_transform(cumulative(base), s -> s .^ 2),
                cumsum(series) .^ 2,
            ),
        )
        inner, ops = _peel_forward(d)
        @test inner === base
        @test _apply_forward_ops(series, ops) ≈ expected
    end
end

@testitem "effective_intensity of one law" begin
    using Distributions

    base = Gamma(2.0, 1.0)
    d = thin(base, 0.3)
    @test effective_intensity(d, ()) === 0.3
    @test effective_intensity(d, ()) === ModifiedDistributions.get_factor(d)

    # Only a thinned law has a factor to read.
    for law in (base, cumulative(base), series_transform(base, s -> 0.5 .* s))
        @test_throws "no declared intensity" effective_intensity(law, ())
    end
    # A path needs a tree to follow.
    @test_throws "load ComposedDistributions.jl" effective_intensity(
        d, (:death,)
    )
end

@testitem "thin_factors lists every thin layer, outermost first" begin
    using Distributions
    using ModifiedDistributions: thin_factors

    g = Gamma(2.0, 1.0)
    @test @inferred(thin_factors(g)) == ()
    @test thin_factors(thin(g, 0.4)) == (0.4,)
    @test @inferred(thin_factors(thin(thin(g, 0.4), 0.7))) == (0.7, 0.4)

    # Other wrappers are peeled through.
    wrapped = affine(
        weight(thin(modify(thin(g, 0.2), 0.3), 0.5), 2.0); scale = 2.0
    )
    @test thin_factors(wrapped) == (0.5, 0.2)
end

@testitem "a thinned law past the end of its support has a gradient" begin
    using Distributions, ForwardDiff

    law(θ) = thin(truncated(Normal(θ[1], 1.0); lower = 0.0, upper = 2.5), θ[2])
    θ = [1.0, 0.6]
    for x in (2.5, 10.0)
        @test logccdf(law(θ), x) ≈ log(0.4)
        @test ForwardDiff.gradient(z -> logccdf(law(z), x), θ) ≈ [0, -2.5]
    end
    xs = [1.0, 10.0]
    @test logccdf(law(θ), xs) ≈ map(x -> logccdf(law(θ), x), xs)
    @test ForwardDiff.gradient(z -> sum(logccdf(law(z), xs)), θ) ≈
        ForwardDiff.gradient(z -> sum(x -> logccdf(law(z), x), xs), θ)
end
