@testitem "thin: a time-varying probability gives a defective law" begin
    using ModifiedDistributions, Distributions, QuadGK, Random

    base = LogNormal(1.0, 0.5)
    p(t) = 0.9 * exp(-0.1 * t)
    d = thin(base, p)
    @test d isa ModifiedDistributions.TimeThinned

    # The density is p(t) * pdf(base, t), and the mass is its integral.
    for t in (0.5, 2.0, 7.0)
        @test pdf(d, t) ≈ p(t) * pdf(base, t)
        @test logpdf(d, t) ≈ log(p(t)) + logpdf(base, t)
    end
    mass = quadgk(t -> p(t) * pdf(base, t), 0, Inf)[1]
    @test occurrence_probability(d) ≈ mass rtol = 1.0e-8
    @test is_defective(d)

    # The cdf integrates the density up to the mass.
    for x in (0.5, 2.0, 6.0)
        @test cdf(d, x) ≈ quadgk(t -> pdf(d, t), 0, x)[1] rtol = 1.0e-6
    end
    @test cdf(d, Inf) ≈ mass
    @test cdf(d, 0.0) == 0.0
    @test ccdf(d, Inf) ≈ 1 - mass
    @test ccdf(d, 2.0) ≈ 1 - cdf(d, 2.0)
    @test ccdf(d, 40.0) ≈
        1 - mass + quadgk(t -> pdf(d, t), 40.0, Inf)[1] rtol = 1.0e-8
    @test exp(logccdf(d, 2.0)) ≈ ccdf(d, 2.0)

    # The quantile inverts the cdf below the mass and is undefined above it.
    for q in (0.1, 0.3, 0.6)
        @test cdf(d, quantile(d, q)) ≈ q atol = 1.0e-7
    end
    @test invlogccdf(d, log(0.6)) ≈ quantile(d, 0.4)
    @test_throws "quantile is undefined" quantile(d, 0.95)

    # A draw is missing when the event is not observed.
    xs = rand(MersenneTwister(1), d, 20_000)
    @test xs isa Vector{Union{Missing, Float64}}
    @test count(ismissing, xs) / length(xs) ≈ 1 - mass atol = 0.01
    seen = collect(skipmissing(xs))
    @test mean(seen) ≈ quadgk(t -> t * pdf(d, t), 0, Inf)[1] / mass rtol = 0.03
end

@testitem "thin: a constant function matches a fixed probability" begin
    using ModifiedDistributions, Distributions

    base = Gamma(2.0, 1.5)
    d = thin(base, t -> 0.4)
    ref = thin(base, 0.4)
    @test occurrence_probability(d) ≈ occurrence_probability(ref) rtol = 1.0e-8
    for x in (0.5, 2.0, 6.0)
        @test cdf(d, x) ≈ cdf(ref, x) rtol = 1.0e-6
        @test logpdf(d, x) ≈ logpdf(ref, x)
    end
    @test quantile(d, 0.2) ≈ quantile(ref, 0.2) rtol = 1.0e-6
end

@testitem "thin: time-varying errors" begin
    using ModifiedDistributions, Distributions

    # A probability outside [0, 1] is rejected where it is evaluated.
    @test_throws "must lie in [0, 1]" thin(Exponential(1.0), t -> 2.0)
    @test_throws "must lie in [0, 1]" thin(Exponential(1.0), t -> -0.1)

    # A discrete base is not thinned by time.
    @test_throws "defined for a continuous" thin(Poisson(3.0), t -> 0.5)

    d = thin(Exponential(2.0), t -> 0.5)
    @test params(d) == params(Exponential(2.0))
    @test get_dist(d) == Exponential(2.0)
    @test insupport(d, 1.0)
    @test !insupport(d, -1.0)
    @test logpdf(d, -1.0) == -Inf
end

@testitem "sampling through a law whose event may not happen" begin
    using Distributions, Random

    base = thin(Exponential(1.0), 0.5)
    twice = rand(Xoshiro(1), thin(base, t -> 0.5), 8_000)
    @test count(!ismissing, twice) / 8_000 ≈ 0.25 atol = 0.02

    # The event cannot be late if it never happens.
    late = rand(Xoshiro(1), conditioned_on(base, t -> t > 0.1), 100)
    @test all(>(0.1), late)
end
