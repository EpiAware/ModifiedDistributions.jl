@testitem "affine construction and validation" setup = [BaseDistFixture] begin
    using ConvolvedDistributions: get_dist_recursive

    inner = base_dist()
    d = affine(inner; scale = 2.0, shift = 1.0)
    @test d isa ModifiedDistributions.Affine
    @test (d.scale, d.shift) == (2.0, 1.0)
    @test params(d) == (params(inner)..., 2.0, 1.0)
    @test eltype(d) == Float64
    @test get_dist(d) === get_dist_recursive(d) === inner

    # The default changes nothing, and mixed number types promote.
    unchanged = affine(inner)
    @test (unchanged.scale, unchanged.shift) == (1.0, 0.0)
    mixed = affine(inner; scale = 2, shift = 1.5)
    @test mixed.scale isa Float64
    @test mixed.shift isa Float64

    for scale in (0.0, -1.0)
        @test_throws "scale must be positive; got $scale" affine(inner; scale)
    end
end

@testitem "affine agrees with the law of the rescaled variable" begin
    using Distributions, Statistics

    # Each law with the law Distributions gives the same variable.
    laws = (
        (affine(Normal(); shift = 3.0), Normal(3.0, 1.0)),
        (affine(Normal(); scale = 2.5), Normal(0.0, 2.5)),
        (affine(Normal(); scale = 2.5, shift = 1.0), Normal(1.0, 2.5)),
        (affine(Gamma(2.0, 1.5); scale = 3.0), Gamma(2.0, 4.5)),
        (
            affine(LogNormal(1.5, 0.5); scale = 2.0),
            LogNormal(1.5 + log(2.0), 0.5),
        ),
        (
            affine(Uniform(0.0, 1.0); scale = 3.0, shift = 2.0),
            Uniform(2.0, 5.0),
        ),
    )
    for (d, ref) in laws
        @test d isa ContinuousUnivariateDistribution
        for p in (0.1, 0.4, 0.9)
            y = quantile(ref, p)
            @test quantile(d, p) ≈ y
            for f in (pdf, logpdf, cdf, logcdf, ccdf, logccdf)
                @test f(d, y) ≈ f(ref, y) atol = 1.0e-12
            end
        end
        for f in (
                minimum, maximum, mean, var, std, median, mode, skewness,
                kurtosis, entropy,
            )
            @test f(d) ≈ f(ref) atol = 1.0e-12
        end
    end

    shifted = affine(Gamma(2.0, 1.5); scale = 3.0, shift = 2.0)
    @test insupport(shifted, 2.5)
    @test !insupport(shifted, 1.0)

    # Forty standard deviations out, where one minus the cdf is zero.
    d = affine(Normal(); scale = 2.0, shift = 1.0)
    @test logccdf(d, 81.0) ≈ logccdf(Normal(), 40.0)
end

@testitem "affine over a count law" begin
    using Distributions

    inner = Poisson(3.0)
    d = affine(inner; scale = 2.0, shift = 1.0)
    ref = 2.0 * inner + 1.0
    @test d isa DiscreteUnivariateDistribution

    # The mass moves to the new grid as it is.
    for k in 0:10
        y = 2.0 * k + 1.0
        @test pdf(d, y) ≈ pdf(inner, k)
        @test logpdf(d, y) ≈ logpdf(inner, k) ≈ logpdf(ref, y)
        @test cdf(d, y) ≈ cdf(inner, k) ≈ cdf(ref, y)
        @test ccdf(d, y) ≈ ccdf(inner, k)
    end
    @test logpdf(d, 2.0) == -Inf
    @test pdf(d, 2.0) == 0.0
    @test !insupport(d, 2.0)
    @test insupport(d, 3.0)

    @test quantile(d, 0.5) ≈ 2.0 * quantile(inner, 0.5) + 1.0
    @test mean(d) ≈ 2.0 * mean(inner) + 1.0
    @test var(d) ≈ 4.0 * var(inner)
    @test (minimum(d), maximum(d)) == (1.0, Inf)
    @test entropy(d) ≈ entropy(inner)
end

@testitem "affine draws follow the law" begin
    using Distributions, Random, Statistics

    d = affine(Normal(1.0, 0.5); scale = 2.0, shift = 1.0)
    xs = rand(MersenneTwister(42), d, 50_000)
    @test mean(xs) ≈ mean(d) atol = 0.05
    @test std(xs) ≈ std(d) atol = 0.05
end

@testitem "affine scores a batch as it scores each point" setup = [
    BaseDistFixture, SpyDistFixture,
] begin
    continuous = affine(base_dist(); scale = 2.0, shift = 1.0)
    discrete = affine(Poisson(3.0); scale = 2.0)
    functions = (logpdf, pdf, cdf, logcdf, ccdf, logccdf)
    for (d, ys) in (
            (continuous, [2.0, 3.5, 5.0, 8.0]),
            (discrete, [0.0, 2.0, 3.0, 4.0]),
        )
        for f in functions
            batched = f(d, ys)
            @test batched ≈ map(y -> f(d, y), ys)
            @test batched isa Vector{Float64}
        end
    end

    # A law with its own method for a batch gets the batch whole.
    spy = SpyDist(base_dist())
    d = affine(spy; scale = 2.0, shift = 1.0)
    foreach(f -> f(d, [2.0, 3.5, 5.0]), functions)
    @test spy.nscalar[] == 0
    @test spy.nvector[] == 6
end

@testitem "a rescaled count law keeps its draws on its grid" begin
    using Distributions, Random

    # Hours to days, and two steps in a row: dividing by the scale again does
    # not give back a whole number.
    once = affine(Poisson(3.0); scale = 0.1, shift = 0.7)
    values = DiscreteNonParametric([0.1, 0.2, 0.7], [0.2, 0.3, 0.5])
    laws = (
        Poisson(3.0) => affine(Poisson(3.0); scale = 1 / 24, shift = 0.5),
        Poisson(200.0) => affine(Poisson(200.0); scale = 1 / 24),
        Poisson(3.0) => affine(once; scale = 1 / 7),
        Skellam(2.0, 3.0) => affine(Skellam(2.0, 3.0); scale = 0.1),
        values => affine(values; scale = 0.3),
    )
    for (base, d) in laws
        y = rand(Xoshiro(1), d, 1000)
        # The same draws of the law inside, whose chances they keep.
        rng = Xoshiro(1)
        chances = [logpdf(base, rand(rng, base)) for _ in 1:1000]
        @test logpdf.(d, y) ≈ chances
        @test logpdf(d, y) ≈ chances
        @test all(insupport.(d, y))
    end

    # The cdf does not lose a step.
    d = affine(Poisson(3.0); scale = 0.1)
    for k in 0:10
        @test cdf(d, 0.1 * k) ≈ cdf(Poisson(3.0), k) rtol = 1.0e-12
        @test ccdf(d, k / 10) ≈ ccdf(Poisson(3.0), k) rtol = 1.0e-12
        @test logpdf(d, 0.1 * k) == logpdf(Poisson(3.0), k)
    end
    modified = modify(d, zeros(12); link = ModifiedDistributions.LogitLink)
    @test pdf(modified, 0.1 * 3) ≈ pdf(Poisson(3.0), 3)

    # A point that is truly off the grid has no mass.
    @test logpdf(d, 0.15) == -Inf
    @test logpdf(d, 0.3 * (1 + 1.0e-12)) == -Inf
    @test !insupport(d, 0.15)

    # Just below a point is not the point.
    for scale in (0.1, 1 / 7, 1.0, 2.0, 3.0, 7.0), shift in (0.0, 1.0)
        moved = affine(DiscreteUniform(0, 60); scale, shift)
        for k in 1:60
            y = scale * k + shift
            @test cdf(moved, y - 8 * eps(y)) ≈ k / 61
            @test cdf(moved, y) ≈ (k + 1) / 61
        end
    end
end
