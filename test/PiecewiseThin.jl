@testitem "thin with breaks and probabilities builds a defective law" begin
    using ModifiedDistributions, Distributions
    using ModifiedDistributions: PiecewiseProbability, TimeThinned, get_prob

    d = thin(Exponential(2.0), [1.0, 2.5], [0.2, 0.9, 0.5])
    @test d isa TimeThinned
    @test get_prob(d) isa PiecewiseProbability
    @test ModifiedDistributions.get_breaks(d) == [1.0, 2.5]
    @test get_prob(d).probabilities == [0.2, 0.9, 0.5]

    # The probability is that of the segment the time falls in, and a breakpoint
    # opens the next segment.
    f = get_prob(d)
    @test f(0.5) == 0.2
    @test f(1.0) == 0.9
    @test f(2.4) == 0.9
    @test f(2.5) == 0.5
    @test f(10.0) == 0.5

    @test is_defective(d)
    @test logpdf(d, 1.7) ≈ log(0.9) + logpdf(Exponential(2.0), 1.7)
    @test pdf(d, 0.5) ≈ 0.2 * pdf(Exponential(2.0), 0.5)

    # A probability of one on every segment leaves the law whole.
    whole = thin(Gamma(2.0, 1.5), [1.0], [1.0, 1.0])
    @test occurrence_probability(whole) ≈ 1.0
    @test cdf(whole, 3.0) ≈ cdf(Gamma(2.0, 1.5), 3.0)
end

@testitem "a piecewise thin rejects bad breaks and probabilities" begin
    using ModifiedDistributions, Distributions

    @test_throws ArgumentError thin(Exponential(2.0), [1.0, 2.0], [0.5, 0.5])
    three = [0.5, 0.5, 0.5]
    @test_throws ArgumentError thin(Exponential(2.0), [2.0, 1.0], three)
    @test_throws ArgumentError thin(Exponential(2.0), [1.0, 1.0], three)
    @test_throws ArgumentError thin(Exponential(2.0), [1.0], [0.5, 1.5])
    @test_throws ArgumentError thin(Exponential(2.0), [1.0], [-0.1, 0.5])
    dnp = DiscreteNonParametric([1, 2], [0.5, 0.5])
    @test_throws ArgumentError thin(dnp, [1.5], [0.5, 0.5])
end

@testitem "the piecewise thin has exact mass, cdf and ccdf" begin
    using ModifiedDistributions, Distributions, QuadGK
    using ModifiedDistributions: TimeThinned, get_prob

    breaks = [1.0, 2.5]
    probs = [0.2, 0.9, 0.5]

    # Against the numeric path with the same probability as a plain function.
    for base in (Exponential(2.0), LogNormal(0.5, 0.6), Gamma(2.0, 1.5))
        d = thin(base, breaks, probs)
        f = get_prob(d)
        numeric = TimeThinned(base, t -> f(t))
        numeric_mass = occurrence_probability(numeric)
        @test occurrence_probability(d) ≈ numeric_mass atol = 1.0e-6
        for x in (0.3, 1.0, 1.7, 2.5, 4.0)
            @test cdf(d, x) ≈ cdf(numeric, x) atol = 1.0e-6
            @test ccdf(d, x) ≈ ccdf(numeric, x) atol = 1.0e-6
            @test cdf(d, x) + ccdf(d, x) ≈ 1.0
        end
        @test cdf(d, Inf) ≈ occurrence_probability(d)
        @test cdf(d, -1.0) == 0.0
    end

    # A base with no lower bound needs no quadrature.
    normal = thin(Normal(2.0, 1.0), [1.0], [0.3, 0.8])
    mass = 0.3 * cdf(Normal(2.0, 1.0), 1.0) +
        0.8 * (1 - cdf(Normal(2.0, 1.0), 1.0))
    @test occurrence_probability(normal) ≈ mass
    @test cdf(normal, 0.0) ≈ 0.3 * cdf(Normal(2.0, 1.0), 0.0)
end

@testitem "the piecewise thin quantile and draws follow the law" begin
    using ModifiedDistributions, Distributions, Random

    d = thin(Exponential(2.0), [1.0, 2.5], [0.2, 0.9, 0.5])
    mass = occurrence_probability(d)
    for p in (0.1, 0.3, 0.5)
        @test cdf(d, quantile(d, p)) ≈ p atol = 1.0e-6
    end
    @test_throws DomainError quantile(d, mass + 0.05)

    # The share of draws that are observed is the occurrence probability.
    draws = rand(Xoshiro(1), d, 20_000)
    @test count(!ismissing, draws) / length(draws) ≈ mass atol = 0.02
    seen = collect(skipmissing(draws))
    @test cdf(d, 2.0) / mass ≈ count(<=(2.0), seen) / length(seen) atol = 0.02
end

@testitem "a piecewise thin differentiates in the parameters of its base" begin
    using Distributions, ForwardDiff

    f(a) = logccdf(thin(Gamma(a, 1.0), [1.0], [0.2, 0.8]), 2.0)
    h = 1.0e-6
    @test ForwardDiff.derivative(f, 2.0) ≈ (f(2.0 + h) - f(2.0 - h)) / 2h rtol =
        1.0e-6
end
