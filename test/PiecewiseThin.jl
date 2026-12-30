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

    # A vector that can hold several types is held as one of a single type.
    mixed = get_prob(thin(Exponential(2.0), Real[1, 2.5], Real[0, 0.9, 1]))
    @test mixed.breaks isa Vector{Float64}
    @test mixed.probabilities isa Vector{Float64}
    @test mixed.probabilities == [0.0, 0.9, 1.0]

    # A probability of one on every segment leaves the law whole.
    whole = thin(Gamma(2.0, 1.5), [1.0], [1.0, 1.0])
    @test occurrence_probability(whole) ≈ 1.0
    @test cdf(whole, 3.0) ≈ cdf(Gamma(2.0, 1.5), 3.0)
end

@testitem "a piecewise thin rejects bad breaks and probabilities" begin
    using ModifiedDistributions, Distributions

    @test_throws "one more probability than" thin(
        Exponential(2.0), [1.0, 2.0], [0.5, 0.5]
    )
    three = [0.5, 0.5, 0.5]
    @test_throws "strictly increasing" thin(Exponential(2.0), [2.0, 1.0], three)
    @test_throws "strictly increasing" thin(Exponential(2.0), [1.0, 1.0], three)
    @test_throws "strictly increasing" thin(Exponential(2.0), [Inf, 1.0], three)
    @test_throws "must lie in [0, 1]" thin(Exponential(2.0), [1.0], [0.5, 1.5])
    @test_throws "must lie in [0, 1]" thin(Exponential(2.0), [1.0], [-0.1, 0.5])
    dnp = DiscreteNonParametric([1, 2], [0.5, 0.5])
    @test_throws "defined for a continuous" thin(dnp, [1.5], [0.5, 0.5])
end

@testitem "a closed period from Inf to Inf thins nothing" begin
    using ModifiedDistributions, Distributions, ForwardDiff

    for base in (Gamma(2.0, 1.5), Uniform(0.0, 4.0), LogNormal(0.5, 0.4))
        never = thin(base, [Inf, Inf], [1.0, 0.0, 1.0])
        # A period that starts and does not end.
        cut = thin(base, [1.0, Inf], [1.0, 0.0, 1.0])
        @test occurrence_probability(never) == 1
        @test occurrence_probability(cut) ≈ cdf(base, 1.0)
        for x in (0.5, 2.0, 3.5)
            for f in (pdf, logpdf, cdf, ccdf)
                @test f(never, x) ≈ f(base, x)
            end
            @test pdf(cut, x) ≈ (x < 1) * pdf(base, x)
            @test cdf(cut, x) ≈ cdf(base, min(x, 1.0))
        end
        @test quantile(never, 0.3) ≈ quantile(base, 0.3)
        @test mean(never) ≈ mean(base)
    end

    # The chance in a period that never comes has no effect.
    law(p) = thin(LogNormal(p[1], p[2]), [p[4], p[5]], [1.0, p[3], 1.0])
    for f in (logpdf, cdf, ccdf)
        slope = ForwardDiff.gradient(
            p -> f(law(p), 2.0), [2.0, 1.5, 0.3, Inf, Inf]
        )
        plain = ForwardDiff.gradient(p -> f(LogNormal(p...), 2.0), [2.0, 1.5])
        @test slope ≈ [plain; zeros(3)]
    end
end

@testitem "the piecewise thin has exact mass, cdf and ccdf" begin
    using ModifiedDistributions, Distributions
    using ModifiedDistributions: get_prob
    using QuadGK: quadgk

    breaks = [1.0, 2.5]
    probs = [0.2, 0.9, 0.5]

    # Against an integral that is split where the probability jumps.
    for base in (Exponential(2.0), LogNormal(0.5, 0.6), Gamma(2.0, 1.5))
        d = thin(base, breaks, probs)
        f = get_prob(d)
        function integral(upper)
            ends = [0.0; filter(<(upper), breaks); upper]
            return first(quadgk(t -> f(t) * pdf(base, t), ends...))
        end
        @test occurrence_probability(d) ≈ integral(Inf) atol = 1.0e-9
        for x in (0.3, 1.0, 1.7, 2.5, 4.0)
            @test cdf(d, x) ≈ integral(x) atol = 1.0e-9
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
    @test_throws "is undefined" quantile(d, mass + 0.05)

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

@testitem "a piecewise thin of a law that may never happen" begin
    using Distributions

    p(t) = t < 1 ? 0.2 : t < 3 ? 0.9 : 0.4
    bases = (
        gate(Gamma(2.0, 1.0), 0.0, 2.0),
        thin(Gamma(2.0, 1.0), 0.7),
        thin(Gamma(2.0, 1.0), t -> exp(-0.2 * t)),
        modify(Gamma(2.0, 1.0), -0.2; link = identity),
        affine(gate(Weibull(1.5, 2.0), 0.5, 3.0); scale = 2.0),
    )
    for base in bases
        # One probability throughout is a plain thin.
        same = thin(base, [1.0], [0.5, 0.5])
        plain = thin(base, 0.5)
        @test occurrence_probability(same) ≈ occurrence_probability(plain)
        for x in (0.5, 1.5, 10.0, Inf)
            @test cdf(same, x) ≈ cdf(plain, x) atol = 1.0e-12
            @test ccdf(same, x) ≈ ccdf(plain, x) atol = 1.0e-12
        end
        # The mass is where the cdf ends, and no more than the base's.
        d = thin(base, [1.0, 3.0], [0.2, 0.9, 0.4])
        @test cdf(d, 1.0e4) ≈ occurrence_probability(d) rtol = 1.0e-8
        @test occurrence_probability(d) < 0.9 * occurrence_probability(base)
        @test is_defective(d)
    end
end

@testitem "moments of a piecewise thin" begin
    using Distributions

    # Over an exponential law the segments have moments in closed form.
    d = thin(Exponential(1.0), [1.0], [0.2, 0.8])
    after = exp(-1.0)
    mass = 0.2 * (1 - after) + 0.8 * after
    first_moment = 0.2 * (1 - 2 * after) + 0.8 * 2 * after
    second_moment = 0.2 * (2 - 5 * after) + 0.8 * 5 * after
    @test mean(d) ≈ first_moment / mass
    @test var(d) ≈ second_moment / mass - (first_moment / mass)^2
end
