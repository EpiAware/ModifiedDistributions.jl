# A modified distribution prints as the call that builds it.

@testitem "a law prints as the call that builds it" begin
    using ModifiedDistributions: IdentityLink, LogitLink, hazard_link,
        shift_effect
    using Distributions

    base = Gamma(2.0, 1.0)
    bins = DiscreteNonParametric([0, 1], [0.4, 0.6])
    above(x) = x > 1
    seen(t) = 0.5
    effect = piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1, 2, 0])
    for (d, text) in (
            affine(base) => "affine(Gamma(2.0, 1.0))",
            affine(base; shift = 0.5) => "affine(Gamma(2.0, 1.0); shift = 0.5)",
            affine(base; scale = 2, shift = 1) =>
                "affine(Gamma(2.0, 1.0); scale = 2.0, shift = 1.0)",
            weight(base) => "weight(Gamma(2.0, 1.0))",
            weight(base, 10) => "weight(Gamma(2.0, 1.0), 10)",
            thin(base, 0.6) => "thin(Gamma(2.0, 1.0), 0.6)",
            cumulative(base) => "cumulative(Gamma(2.0, 1.0))",
            series_transform(base, cumsum) =>
                "series_transform(Gamma(2.0, 1.0), cumsum)",
            modify(base, 0.5) => "modify(Gamma(2.0, 1.0), 0.5)",
            modify(base, 0.5; link = identity) =>
                "modify(Gamma(2.0, 1.0), 0.5; link = identity)",
            modify(base, sqrt; link = hazard_link(sqrt, abs2)) =>
                "modify(Gamma(2.0, 1.0), sqrt; link = hazard_link(sqrt, abs2))",
            modify(bins, [0.1, 0.2]; link = LogitLink) =>
                "modify($bins, [0.1, 0.2]; link = logit)",
            modify(base, effect) => "modify(Gamma(2.0, 1.0), " *
                "piecewise_effect(; breaks = [1.0, 3.0], " *
                "multipliers = [1, 2, 0]))",
            gate(base, 1.0, 3.0) => "gate(Gamma(2.0, 1.0), 1.0, 3.0)",
            tilt(Uniform(0.0, 1.0), 0.1) => "tilt(Uniform(0.0, 1.0), 0.1)",
            thin(base, seen) => "thin(Gamma(2.0, 1.0), seen)",
            thin(base, [1.0], [0.3, 0.5]) =>
                "thin(Gamma(2.0, 1.0), [1.0], [0.3, 0.5])",
            conditioned_on(base, above) =>
                "conditioned_on(Gamma(2.0, 1.0), above)",
            conditioned_on(base, above; prob = 0.7, max_tries = 5) =>
                "conditioned_on(Gamma(2.0, 1.0), above; " *
                "prob = 0.7, max_tries = 5)",
            thin(affine(modify(base, 0.5); shift = 1.0), 0.6) =>
                "thin(affine(modify(Gamma(2.0, 1.0), 0.5); shift = 1.0), 0.6)",
        )
        @test sprint(show, d) == text
        @test sprint(show, MIME"text/plain"(), d) == text
    end
    # A gate that has lost its opening is no longer a call of `gate`.
    closing = shift_effect(gate(base, 1.0, 3.0).effect, 2.0)
    @test sprint(show, closing) ==
        "piecewise_effect(; breaks = [1.0], multipliers = [1.0, 0.0])"
    probability = thin(base, [1.0], [0.3, 0.5]).prob
    @test sprint(show, probability) ==
        "PiecewiseProbability([1.0], [0.3, 0.5])"
end

@testitem "a wrong argument is named in the error" begin
    using Distributions

    base = Gamma(2.0, 1.0)
    @test_throws "not its type: `Gamma`" affine(Gamma; shift = 1.0)
    @test_throws "got -1.0" affine(base; scale = -1.0)
    @test_throws "got 60" thin(base, 60)
    @test_throws "got -2" weight(base, -2)
    @test_throws "`fill(effect, n)`" modify(Poisson(3.0), 0.5)
    @test_throws "from LogExpFunctions" modify(base, 0.5; link = :logit)

    # One effect for each point, where the law has an end.
    bins = DiscreteNonParametric([0, 1, 2], [0.2, 0.3, 0.5])
    for law in (bins, affine(bins; shift = 1.0), Binomial(2, 0.4))
        for n in (1, 2, 4)
            @test_throws "has 3 points" modify(law, zeros(n))
        end
        @test sum(pdf(modify(law, zeros(3)), 0:3)) ≈ 1
    end
    @test pdf(modify(Poisson(3.0), zeros(2)), 1) ≈ 1 - pdf(Poisson(3.0), 0)
end

@testitem "a weighted record is checked" begin
    using Distributions

    base = Gamma(2.0, 1.0)
    one, several = weight(base), weight(base, [1, 2])
    @test_throws "got -3" logpdf(one, (value = 2.0, weight = -3))
    @test_throws "got -3" logpdf(
        several, (values = [1.0, 2.0], weights = [1, -3])
    )
    for f in (logpdf, loglikelihood), d in (one, several)
        @test_throws "(:value, :wieght)" f(d, (value = 2.0, wieght = 3))
        @test_throws "(value = x, weight = w)" f(d, (weight = 3, value = 2.0))
    end
end
