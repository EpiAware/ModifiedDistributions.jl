# Laws with a modified hazard: how one is built, and that it has the hazard it
# should.

@testsnippet ModifiedLaws begin
    using Distributions
    using LogExpFunctions: logit, logistic
    using ModifiedDistributions: hazard_link

    hazard(d, t) = exp(logpdf(d, t) - logccdf(d, t))
    lognormal, weibull = LogNormal(1.5, 0.5), Weibull(1.5, 2.0)
    steps = piecewise_effect(;
        breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5]
    )
    level(t) = t < 1 ? 1.0 : t < 3 ? 2.0 : 0.5
    cloglog = hazard_link(h -> log(-log1p(-h)), η -> -expm1(-exp(η)))

    # Each law with the hazard it should have and the share of events that
    # happen.
    laws = (
        "log" => (
            modify(lognormal, 0.5), t -> exp(0.5) * hazard(lognormal, t), 1.0,
        ),
        "log, less" => (
            modify(Gamma(2.0, 1.5), -0.7),
            t -> exp(-0.7) * hazard(Gamma(2.0, 1.5), t), 1.0,
        ),
        "additive" => (
            modify(weibull, 0.3; link = identity),
            t -> hazard(weibull, t) + 0.3, 1.0,
        ),
        "additive from 1 to 3" => (
            modify(Uniform(1.0, 3.0), 0.4; link = identity),
            t -> 1 / (3 - t) + 0.4, 1.0,
        ),
        "additive, less" => (
            modify(Weibull(2.0, 3.0), -0.1; link = identity),
            t -> max(2t / 9 - 0.1, 0), 1.0,
        ),
        "additive, cut off" => (
            modify(lognormal, -0.4; link = identity),
            t -> max(hazard(lognormal, t) - 0.4, 0), 0.042346,
        ),
        "function" => (
            modify(lognormal, t -> 0.1t),
            t -> exp(0.1t) * hazard(lognormal, t), 1.0,
        ),
        "additive function" => (
            modify(lognormal, t -> 0.1t; link = identity),
            t -> hazard(lognormal, t) + 0.1t, 1.0,
        ),
        "additive function, cut off" => (
            modify(lognormal, t -> -0.4; link = identity),
            t -> max(hazard(lognormal, t) - 0.4, 0), 0.042346,
        ),
        "logit" => (
            modify(Exponential(5.0), 0.5; link = logit),
            t -> logistic(logit(0.2) + 0.5), 1.0,
        ),
        "own link" => (
            modify(Exponential(5.0), 0.5; link = cloglog),
            t -> cloglog.invlink(cloglog.g(0.2) + 0.5), 1.0,
        ),
        "steps" => (
            modify(weibull, steps), t -> level(t) * hazard(weibull, t), 1.0,
        ),
        "gate" => (
            gate(weibull, 1.0, 3.0),
            t -> (1 <= t < 3) * hazard(weibull, t),
            1 - ccdf(weibull, 3.0) / ccdf(weibull, 1.0),
        ),
    )
end

@testitem "a modified law has the hazard it should" setup = [ModifiedLaws] begin
    using QuadGK

    # One integrand for every law, so that `quadgk` is compiled once.
    current = Ref{Function}(identity)
    integrand(t) = Float64(current[](t))

    for (name, (d, expected, mass)) in laws
        @testset "$name" begin
            lo = minimum(d)
            # The last is past every break.
            xs = filter(x -> insupport(d, x), lo .+ [0.5, 0.9, 1.5, 1.9, 3.5])
            current[] = expected
            for x in xs
                # The breaks help the integral, not the law.
                ends = [lo; filter(t -> lo < t < x, [1.0, 3.0]); x]
                H, _ = quadgk(integrand, ends...; rtol = 1.0e-9)
                @test logccdf(d, x) ≈ -H atol = 1.0e-7
                @test logpdf(d, x) ≈ log(expected(x)) - H atol = 1.0e-7
                @test cdf(d, x) ≈ -expm1(-H) atol = 1.0e-7
                @test ccdf(d, x) ≈ 1 - cdf(d, x)
                @test logcdf(d, x) ≈ log(cdf(d, x))
                @test pdf(d, x) ≈ exp(logpdf(d, x))
            end
            for f in (logpdf, pdf, cdf, logcdf, ccdf, logccdf)
                @test f(d, xs) isa Vector{Float64}
                @test f(d, xs) ≈ [f(d, x) for x in xs]
            end
            @test insupport(d, lo + 1) && !insupport(d, lo - 1)
            @test (logpdf(d, lo - 1), logccdf(d, lo - 1)) == (-Inf, 0.0)
            @test cdf(d, lo) == 0
            @test occurrence_probability(d) ≈ mass atol = 1.0e-6
            @test cdf(d, 1.0e6) ≈ mass atol = 1.0e-6
            @test is_defective(d) == (mass < 1)
        end
    end
end

@testitem "a modified law inverts" setup = [ModifiedLaws] begin
    for (name, (d, _, mass)) in laws
        @testset "$name" begin
            for p in mass .* (0.05, 0.5, 0.95)
                @test cdf(d, quantile(d, p)) ≈ p rtol = 1.0e-6
                @test logccdf(d, invlogccdf(d, log1p(-p))) ≈ log1p(-p) rtol =
                    1.0e-6
            end
            @test quantile(d, 0.0) == invlogccdf(d, 0.0) == minimum(d)
            for p in (-0.1, 1.1)
                @test_throws "in [0, 1]" quantile(d, p)
            end
            for lp in (0.1, NaN)
                @test_throws "in (-Inf, 0]" invlogccdf(d, lp)
            end
            if mass < 1
                never = r"is undefined|cannot be reached|is never reached"
                for p in ((1 + mass) / 2, 1.0)
                    @test_throws never quantile(d, p)
                end
                for lp in (log1p(-mass) - 0.5, -Inf)
                    @test_throws never invlogccdf(d, lp)
                end
                continue
            end
            @test quantile(d, 1.0) == invlogccdf(d, -Inf) == maximum(d)
            # `1 - exp(lp)` is one to every digit from about -37.
            for lp in (-10.0, -50.0, -1000.0)
                isfinite(maximum(d)) && lp < -10 && continue
                @test logccdf(d, invlogccdf(d, lp)) ≈ lp rtol = 1.0e-6
            end
        end
    end
end

@testitem "a modified law draws from its cdf" setup = [ModifiedLaws] begin
    using Random

    for (name, (d, _, mass)) in laws
        @testset "$name" begin
            draws = rand(Xoshiro(1), d, 10_000)
            @test any(ismissing, draws) == (mass < 1)
            @test rand(Xoshiro(2), d) isa Union{Missing, Float64}
            seen = collect(skipmissing(draws))
            @test length(seen) / 10_000 ≈ mass atol = 0.02
            for p in (0.2, 0.5, 0.8)
                @test count(<=(quantile(d, p * mass)), seen) / length(seen) ≈
                    p atol = 0.05
            end
        end
    end
end

@testitem "what a modified law reports about itself" setup = [
    ModifiedLaws,
] begin
    using ConvolvedDistributions: get_dist_recursive
    using ModifiedDistributions: IdentityLink, LogLink, LogitLink, Modified,
        PiecewiseEffect, get_effect

    d = modify(lognormal, 0.5)
    @test d isa Modified && d isa UnivariateDistribution{Continuous}
    @test get_dist(d) === get_dist_recursive(d) === lognormal
    @test (d.link, get_effect(d)) == (LogLink, 0.5)
    @test params(d) == (params(lognormal)..., 0.5)
    @test eltype(d) == Float64
    # A function or a set of steps is not a parameter.
    @test params(modify(lognormal, sin)) == params(lognormal)
    @test params(modify(lognormal, steps)) == params(lognormal)
    @test get_effect(modify(lognormal, sin)) === sin
    @test steps isa PiecewiseEffect
    @test (steps.breaks, steps.multipliers) == ([1.0, 3.0], [1.0, 2.0, 0.5])

    for (link, named) in (
            (log, LogLink), (identity, IdentityLink), (logit, LogitLink),
            (LogLink, LogLink), (cloglog, cloglog),
        )
        @test modify(lognormal, 0.5; link).link === named
    end
    @test cloglog.invlink(cloglog.g(0.3)) ≈ 0.3
end

@testitem "an effect or link that does not fit is refused" setup = [
    ModifiedLaws,
] begin
    using QuadGK

    count = Poisson(3.0)
    @test_throws "discrete base distribution needs" modify(count, 0.5)
    @test_throws "discrete base distribution needs" modify(count, steps)
    @test_throws "one effect for each bin" modify(count, Float64[])
    @test_throws "per-bin vector effect requires" modify(lognormal, [0.1, 0.2])
    @test_throws "got effect::Tuple" modify(lognormal, (0.1, 0.2))
    @test_throws "finite lower support bound" modify(
        Normal(), 0.5; link = identity
    )
    for link in (:log, :nope, sqrt)
        @test_throws "hazard_link" modify(lognormal, 0.5; link)
    end
    for link in (identity, logit)
        @test_throws "only pairs with the log link" modify(
            lognormal, steps; link
        )
    end
    # The hazard of a density can be above one, where `logit` has no value.
    narrow = modify(Gamma(2.0, 0.2), 0.5; link = logit)
    raised(t) = logistic(logit(hazard(Gamma(2.0, 0.2), t)) + 0.5)
    @test logpdf(narrow, 0.02) ≈
        log(raised(0.02)) - quadgk(raised, 0.0, 0.02)[1]
    @test_throws "hazard between 0 and 1" logpdf(narrow, 3.0)
    @test_throws "hazard between 0 and 1" cdf(narrow, 3.0)

    for (breaks, multipliers, message) in (
            ([1.0], [1.0], "one more multiplier than"),
            ([1.0, 1.0], [1.0, 2.0, 0.5], "strictly increasing"),
            ([3.0, 1.0], [1.0, 2.0, 0.5], "strictly increasing"),
            ([1.0], [1.0, -2.0], "non-negative"),
        )
        @test_throws message piecewise_effect(; breaks, multipliers)
    end
    @test_throws "opens < closes" gate(weibull, 3.0, 1.0)
    @test_throws "opens < closes" gate(weibull, 1.0, 1.0)
end

@testitem "a discrete law has the hazard it should under every link" setup = [
    ModifiedLaws,
] begin
    using Random
    using ModifiedDistributions: apply_hazard_effects

    pmf = [0.1, 0.2, 0.3, 0.25, 0.15]
    base = DiscreteNonParametric(0:4, pmf)
    baseline = pmf ./ reverse(cumsum(reverse(pmf)))
    for (link, effect) in (
            (log, [0.3, -0.2, 0.1, -0.4, 0.0]),
            (identity, [0.2, -0.05, 0.1, 0.0, 0.0]),
            (logit, [0.3, -0.2, 0.1, 5.0, 0.0]),
            (cloglog, [0.3, -0.2, 0.1, -3.0, 0.0]),
        )
        d = modify(base, effect; link)
        @test d isa UnivariateDistribution{Discrete}
        # The last bin takes every event that is left.
        g, inverse = d.link.g, d.link.invlink
        h = [inverse.(g.(baseline[1:4]) .+ effect[1:4]); 1.0]
        expected = h .* cumprod([1.0; 1 .- h[1:4]])
        @test pdf.(d, 0:4) ≈ expected
        @test cdf.(d, 0:4) ≈ cumsum(expected)
        @test ccdf.(d, 0:3) ≈ 1 .- cumsum(expected)[1:4]
        @test logccdf(d, 2) ≈ log(ccdf(d, 2))
        @test cdf.(d, (-1, 5)) == (0, 1)
        @test pdf.(d, (-1, 5)) == (0, 0)
        link === logit &&
            @test apply_hazard_effects(pmf, effect) ≈ expected
        @test occurrence_probability(d) == 1 && !is_defective(d)
        same = DiscreteNonParametric(0:4, expected)
        for lp in (0.0, -0.1, -0.5, -1.5, -5.0, -Inf)
            @test invlogccdf(d, lp) == invlogccdf(same, lp)
        end
        @test_throws "requires lp in" invlogccdf(d, 0.05)
        @test rand(Xoshiro(1), d) in 0:4
        draws = rand(Xoshiro(1), d, 10_000)
        @test [count(==(x), draws) for x in 0:4] ./ 10_000 ≈ expected atol =
            0.03
    end
    # No effect returns the base.
    @test pdf.(modify(base, zeros(5)), 0:4) ≈ pmf
end

@testitem "the hazards of a vector of masses" begin
    using ModifiedDistributions: apply_hazard_effects, delay_hazard,
        hazard_to_pmf

    pmf = [0.2, 0.3, 0.3, 0.2]
    @test delay_hazard(pmf) ≈ [0.2, 0.375, 0.6, 1.0]
    @test hazard_to_pmf(delay_hazard(pmf)) ≈ pmf
    @test apply_hazard_effects(pmf, zeros(4)) ≈ pmf
    @test_throws "one entry per delay" apply_hazard_effects(pmf, [0.1, 0.2])
end

@testitem "a cut off law far past the hazard it has" setup = [
    ModifiedLaws,
] begin
    # A far point does not make the search for the cut-off step over it.
    d = modify(lognormal, -0.4; link = identity)
    @test cdf(d, 500.0) ≈ cdf(d, 1.0e4) ≈ cdf(d, 1.0e6)
    # With an end to the support, all that can happen has happened there.
    bounded = truncated(lognormal; upper = 10.0)
    d = modify(bounded, -0.4; link = identity)
    @test occurrence_probability(d) == cdf(d, 10.0)
end

@testitem "a modified law can be much wider than its base" begin
    using Distributions, Random

    # An Exponential stays one, with another rate.
    for (d, rate) in (
            (modify(Exponential(2.0), t -> -1.5), exp(-1.5) / 2),
            (modify(Exponential(2.0), -0.4; link = identity), 0.1),
            (modify(Exponential(1.0), -0.99; link = identity), 0.01),
        )
        @test !is_defective(d)
        for lp in (-1.0, -10.0, -50.0)
            @test invlogccdf(d, lp) ≈ -lp / rate rtol = 1.0e-6
        end
        @test quantile(d, 1 - 1.0e-6) ≈ log(1.0e6) / rate rtol = 1.0e-6
        @test mean(rand(Xoshiro(1), d, 20_000)) ≈ 1 / rate rtol = 0.03
    end
end

@testitem "the edges of a stepped hazard" setup = [ModifiedLaws] begin
    stepped(base, breaks, multipliers) =
        modify(base, piecewise_effect(; breaks, multipliers))

    # A break belongs to the segment after it, and the survival has no jump.
    opens = stepped(weibull, [1.0], [0.0, 1.0])
    @test ccdf(opens, 0.999) == ccdf(opens, 1.0) == 1
    @test pdf(opens, 0.999) == 0
    @test pdf(opens, 1.0) > 0
    # One segment is a scalar effect, and none of the hazard is no event.
    doubled = stepped(weibull, Float64[], [2.0])
    for x in (0.5, 1.5, 3.0)
        @test logccdf(doubled, x) ≈ 2 * logccdf(weibull, x)
        @test logpdf(doubled, x) ≈ logpdf(modify(weibull, log(2.0)), x)
    end
    @test occurrence_probability(stepped(weibull, Float64[], [0.0])) == 0
    # A break where the support starts, and whole numbers.
    base = Exponential(2.0)
    @test logccdf(stepped(base, [0.0], [1.0, 2.0]), 1.0) ≈
        2 * logccdf(base, 1.0)
    @test cdf(gate(base, 1, 3), 2) ≈ cdf(gate(base, 1.0, 3.0), 2.0)
    # A small last multiplier is still enough for every event to happen.
    @test occurrence_probability(stepped(weibull, [1.0], [1.0, 0.01])) == 1
    # Steps past the end of the support, or far out, add nothing.
    unit = Uniform(0.0, 2.0)
    @test occurrence_probability(gate(unit, 1.0, 3.0)) ≈ 1
    @test occurrence_probability(gate(unit, 3.0, 4.0)) == 0
    @test cdf(stepped(unit, [1.0], [1.0, 0.0]), 2.0) ≈ 0.5
    @test ccdf(gate(weibull, 1.0, 3.0), 1.0e300) ≈
        ccdf(gate(weibull, 1.0, 3.0), 3.0)
end

@testitem "layers pass an inverse survival on" setup = [ModifiedLaws] begin
    m = modify(LogNormal(1.0, 0.5), 0.3)
    shifted = affine(m; scale = 2.0, shift = 1.0)
    @test invlogccdf(shifted, -100.0) ≈ 1 + 2 * invlogccdf(m, -100.0)
    @test invlogccdf(weight(m, 3.0), -50.0) == invlogccdf(m, -50.0)
    # A thin has a survival of at least 0.6 here.
    @test invlogccdf(thin(m, 0.4), -0.2) ≈
        invlogccdf(m, log((exp(-0.2) - 0.6) / 0.4))
    @test_throws "is never reached" invlogccdf(thin(m, 0.4), -50.0)
end

@testitem "additive hazards: the density and its slope at a zero effect" begin
    using Distributions, ForwardDiff

    base = Gamma(2.0, 1.0)
    score(β) = logpdf(modify(base, β; link = identity), 3.0)
    @test score(0.0) ≈ logpdf(base, 3.0)
    # d/dβ of log(h + β) - βt, with h the base hazard.
    hazard = pdf(base, 3.0) / ccdf(base, 3.0)
    @test ForwardDiff.derivative(score, 0.0) ≈ 1 / hazard - 3.0
    @test ForwardDiff.derivative(score, 0.4) ≈ 1 / (hazard + 0.4) - 3.0
end

@testitem "proportional hazards: extreme quantiles and far-tail densities" begin
    using Distributions

    # An Exponential stays an Exponential with rate `exp(β)`.
    for (p, β) in ((1.0e-20, 0.0), (0.5, 40.0), (0.5, -40.0))
        @test quantile(modify(Exponential(1.0), β), p) ≈ -log1p(-p) / exp(β)
    end
    for base in (Normal(0.0, 1.0), Weibull(2.0, 1.0))
        @test logpdf(modify(base, -1.0), 1.0e200) == -Inf
    end
end

@testitem "a hazard modification of a thinned law keeps the thinning" begin
    using Distributions, Random

    # Thinning a unit Exponential by 0.5 gives the survival `1 - F / 2`.
    base = thin(Exponential(1.0), 0.5)
    laws = (
        "log link" => (modify(base, 1.0), 1 - 0.5^exp(1.0)),
        "no additive effect" => (modify(base, 0.0; link = identity), 0.5),
        "additive effect" => (modify(base, 0.2; link = identity), 1.0),
        "callable effect" => (modify(base, t -> 0.0; link = log), 0.5),
        "piecewise" => (
            modify(
                base,
                piecewise_effect(; breaks = [1.0], multipliers = [1.0, 2.0])
            ), 1 - 0.5^2 / (1 - (1 - exp(-1.0)) / 2),
        ),
    )
    for (name, (d, mass)) in laws
        @testset "$name" begin
            @test occurrence_probability(d) ≈ mass rtol = 1.0e-6
            @test cdf(d, 200.0) ≈ mass rtol = 1.0e-6
            xs = rand(Xoshiro(1), d, 4_000)
            @test count(!ismissing, xs) / 4_000 ≈ mass atol = 0.03
        end
    end

    # The clamp of a negative effect follows the thinned hazard, which falls
    # below 0.2 once `exp(-t) / (1 + exp(-t)) < 0.2`, at `t = log(4)`.
    clamped = modify(base, -0.2; link = identity)
    knot = log(4.0)
    @test cdf(clamped, 10.0) ≈ 1 - ccdf(base, knot) * exp(0.2 * knot) rtol =
        1.0e-6

    @test_throws "modify the law first and thin the result" modify(
        thin(DiscreteNonParametric([0, 1], [0.5, 0.5]), 0.5), zeros(2)
    )
end

@testitem "a discrete reporting hazard keeps its tail and small masses" begin
    using Distributions

    # The hazards worked out in high precision, where one bin's survival is the
    # product of the earlier non-reporting probabilities.
    n = 40
    exact = setprecision(BigFloat, 400) do
        p = [big(3.0)^k * exp(-big(3.0)) / factorial(big(k)) for k in 0:(n - 1)]
        left = reverse(cumsum(reverse(p)))
        hazards = exp(big(-2.0)) .* p ./ left
        hazards[end] = 1
        surv = cumprod([big(1.0); 1 .- hazards[1:(end - 1)]])
        Float64.(surv .* hazards)
    end
    d = modify(Poisson(3.0), fill(-2.0, n))
    @test pdf.(d, 0:(n - 1)) ≈ exact rtol = 1.0e-10
    @test all(isapprox.(pdf.(d, 0:(n - 1)), exact; rtol = 1.0e-8))

    # No effect on the logit scale returns the base, small masses included.
    masses = [1.0e-20, 1.0e-15, 0.5, 0.5 - 1.0e-15]
    base = DiscreteNonParametric([0, 1, 2, 3], masses)
    same = modify(base, zeros(4); link = ModifiedDistributions.LogitLink)
    @test all(isapprox.(pdf.(same, 0:3), masses; rtol = 1.0e-10))
end

@testitem "the quantile of a discrete modified law" begin
    using Distributions

    base = DiscreteNonParametric([0, 1, 4], [0.2, 0.3, 0.5])
    d = modify(base, zeros(3))
    for q in (0.0, 0.1, 0.2, 0.3, 0.9, 1.0)
        @test quantile(d, q) == quantile(base, q)
    end
    @test_throws "requires p in [0, 1]" quantile(d, 1.1)
end

@testitem "a discrete effect that gives an impossible hazard is refused" begin
    using Distributions, ForwardDiff

    # Twice the log effect takes the second bin's hazard above one.
    above = modify(Binomial(4, 0.5), [2.0, 2.0, 0.0, 0.0, 0.0])
    # An additive effect takes the first below zero.
    below = modify(
        Binomial(4, 0.5), [-0.2, 0.0, 0.0, 0.0, 0.0]; link = identity
    )
    for (d, bin) in ((above, 2), (below, 1))
        # A sampler can move away from here.
        @test all(==(-Inf), logpdf.(d, 0:4))
        for f in (pdf, cdf, ccdf, logcdf, logccdf)
            @test_throws "bin $bin gives a hazard" f(d, 1)
        end
        @test_throws "use the logit link" quantile(d, 0.5)
        @test_throws "use the logit link" mean(d)
    end
    score(e) = logpdf(
        modify(Binomial(4, 0.5), [e[1], 0.0, 0.0, 0.0, 0.0]), 1
    )
    @test iszero(ForwardDiff.gradient(score, [5.0]))
    # The helper for a plain vector says the same.
    apply = ModifiedDistributions._apply_hazard_link
    @test_throws "bin 1 gives a hazard" apply(
        [0.6, 0.4], [1.0, 0.0], ModifiedDistributions.LogLink
    )

    # A hazard of exactly one is possible, and so is one at the last point.
    whole = modify(Binomial(1, 0.5), [log(2.0), 0.0])
    @test pdf.(whole, 0:1) ≈ [1.0, 0.0] atol = 1.0e-15
    logit = modify(
        Binomial(4, 0.5), [2.0, 2.0, 0.0, 0.0, 0.0];
        link = ModifiedDistributions.LogitLink
    )
    @test sum(pdf.(logit, 0:4)) ≈ 1
    @test all(p -> 0 <= p <= 1, pdf.(logit, 0:4))
end

@testitem "a modified law at infinity" begin
    using Distributions

    g = Gamma(2.0, 1.0)
    curve(t) = 0.3 * exp(-t)
    effect = piecewise_effect(; breaks = [1.0], multipliers = [0.5, 2.0])
    laws = (
        modify(g, 0.3), modify(g, 0.2; link = identity),
        modify(g, -0.2; link = identity), modify(g, 0.0; link = identity),
        modify(LogNormal(1.5, 0.5), -0.4; link = identity),
        modify(LogNormal(1.5, 0.5), t -> -0.4; link = identity),
        modify(g, curve), modify(g, effect), gate(g, 0.0, 2.0),
    )
    for d in laws
        @test cdf(d, Inf) ≈ occurrence_probability(d)
        @test ccdf(d, Inf) ≈ 1 - occurrence_probability(d) atol = 1.0e-12
        @test pdf(d, Inf) == 0
    end
end

@testitem "a discrete modified law has mass on its points alone" begin
    using Distributions

    laws = (
        modify(Poisson(2.0), zeros(6)), modify(Poisson(2.0), fill(0.1, 6)),
        modify(
            DiscreteNonParametric([0.0, 0.5, 2.0], [0.2, 0.3, 0.5]), zeros(3)
        ),
        modify(affine(Poisson(2.0); scale = 0.1), zeros(6)),
    )
    for d in laws
        points = ModifiedDistributions._discrete_grid(d)
        @test sum(pdf.(d, points)) ≈ 1
        @test maximum(d) == last(points)
        @test minimum(d) == first(points)
        for x in points
            @test insupport(d, x)
            @test logpdf(d, x) ≈ log(pdf(d, x))
            @test pdf(d, x) > 0
        end
        for x in (points[2] + 0.03, last(points) + 0.03, last(points) + 1, -1.0)
            @test !insupport(d, x)
            @test pdf(d, x) == 0
            @test logpdf(d, x) == -Inf
        end
        # The cdf is a step, so it still has a value between two points.
        @test cdf(d, points[2] + 0.03) == cdf(d, points[2])
        @test cdf(d, maximum(d)) ≈ 1
        @test quantile(d, 1.0) == maximum(d)
    end
end

@testitem "a vector of points on a discrete law matches each point" begin
    using Distributions, ForwardDiff

    base = NegativeBinomial(5.0, 0.4)
    d = modify(base, fill(0.05, 12))
    xs = [3.0, 0.0, 2.5, 3.0, 11.0, 12.0, -1.0]
    for f in (pdf, logpdf, cdf, logcdf, ccdf, logccdf)
        @test f(d, xs) ≈ [f(d, x) for x in xs]
        @test f(weight(d, 1.0), xs) ≈ [f(d, x) for x in xs]
    end
    counts = [0, 2, 2, 5]
    @test loglikelihood(d, counts) ≈ sum(logpdf.(d, counts))
    score(e) = loglikelihood(modify(base, fill(e[1], 12)), counts)
    each(e) = sum(logpdf.(modify(base, fill(e[1], 12)), counts))
    @test ForwardDiff.gradient(score, [0.05]) ≈
        ForwardDiff.gradient(each, [0.05])
    # An impossible effect rules out every point, with a zero gradient.
    @test score([5.0]) == -Inf
    @test iszero(ForwardDiff.gradient(score, [5.0]))
end

@testitem "an added hazard draws the earlier of two times" begin
    using Distributions, Random

    g = Gamma(2.0, 1.0)
    # A thinned or gated base may never happen, and the added hazard still does.
    for base in (g, affine(g; shift = 1.0), thin(g, 0.5), gate(g, 0.5, 2.0))
        d = modify(base, 0.4; link = identity)
        draws = rand(Xoshiro(1), d, 20_000)
        @test draws isa Vector{Float64}
        for x in (1.5, 2.5, 4.0)
            @test count(<=(x), draws) / 20_000 ≈ cdf(d, x) atol = 0.015
        end
    end
    # With no added hazard the base can still never happen.
    never = modify(thin(g, 0.5), 0.0; link = identity)
    @test any(ismissing, rand(Xoshiro(1), never, 100))
end

@testitem "a vector of points on a piecewise law matches each point" begin
    using Distributions, ForwardDiff

    xs = [0.5, 3.0, 1.0, 7.5, 2.0, 0.0, -1.0, Inf]
    laws = (
        modify(
            Gamma(2.0, 1.0), piecewise_effect(;
                breaks = [1.0, 2.0, 4.0], multipliers = [0.5, 2.0, 0.0, 1.0]
            )
        ),
        gate(LogNormal(0.5, 0.4), 1.0, 3.0),
        # A break before the support starts.
        modify(
            affine(Gamma(2.0, 1.0); shift = 1.5), piecewise_effect(;
                breaks = [1.0, 2.0], multipliers = [0.5, 2.0, 1.0]
            )
        ),
    )
    for d in laws, f in (pdf, logpdf, cdf, logcdf, ccdf, logccdf)
        @test f(d, xs) ≈ [f(d, x) for x in xs]
    end
    @test isempty(logpdf(first(laws), Float64[]))

    function law(θ)
        return modify(
            Gamma(θ[1], 1.0), piecewise_effect(;
                breaks = [θ[2], 3.0], multipliers = θ[3:5]
            )
        )
    end
    data = [0.5, 1.5, 4.0]
    θ = [2.0, 1.0, 0.5, 2.0, 1.2]
    @test ForwardDiff.gradient(z -> loglikelihood(law(z), data), θ) ≈
        ForwardDiff.gradient(z -> sum(logpdf.(law(z), data)), θ)
end

@testitem "a law keeps its own copy of an array" begin
    using Distributions

    breaks, values = [1.0, 3.0], [0.5, 0.9, 0.2]
    g = Gamma(2.0, 1.0)
    laws = (
        modify(g, piecewise_effect(; breaks, multipliers = values)),
        thin(g, breaks, values),
        modify(Poisson(1.0), values; link = ModifiedDistributions.LogitLink),
    )
    before = [cdf(d, 2.0) for d in laws]
    breaks .= [0.1, 0.2]
    values .= 0.0
    @test [cdf(d, 2.0) for d in laws] == before
end

@testitem "the survival of a Gamma or Beta base inverts in both tails" begin
    using Distributions, ForwardDiff

    for base in (Gamma(2.0, 1.0), Gamma(0.05, 3.0), Beta(2.0, 3.0))
        d = modify(base, 0.3)
        for lp in (-1.0e-12, -0.5, -5.0, -25.0)
            @test logccdf(d, invlogccdf(d, lp)) ≈ lp rtol = 1.0e-6
        end
        @test invlogccdf(d, 0.0) == minimum(d)
        @test invlogccdf(d, -Inf) == maximum(d)
    end
    # The slope of the inverse is the inverse of the slope.
    d = modify(Gamma(2.0, 1.0), 0.3)
    slope = ForwardDiff.derivative(lp -> invlogccdf(d, lp), -60.0)
    x = invlogccdf(d, -60.0)
    @test slope ≈ -exp(logccdf(d, x) - logpdf(d, x))
end

@testitem "an added hazard stops at the end of the support" begin
    using Distributions, Random

    # A base that never happens four times in ten, and by 2.5 if it does.
    base = thin(truncated(Normal(1.0, 1.0), 0.0, 2.5), 0.6)
    mass = 1 - 0.4 * exp(-0.3 * 2.5)
    for effect in (0.3, t -> 0.3)
        d = modify(base, effect; link = identity)
        @test maximum(d) == 2.5
        @test occurrence_probability(d) ≈ mass
        @test cdf(d, 2.5) ≈ mass
        @test cdf(d, 10.0) ≈ mass
        @test logccdf(d, 10.0) ≈ log1p(-mass)
        draws = rand(Xoshiro(1), d, 5000)
        seen = collect(skipmissing(draws))
        @test maximum(seen) <= 2.5
        @test length(seen) / 5000 ≈ mass atol = 0.02
        @test mean(seen) ≈ mean(d) atol = 0.03
    end
end

@testitem "an added hazard where the density starts at zero" begin
    using Distributions, ForwardDiff

    # The density at 0 is the added hazard, whatever the base.
    for family in (Gamma, LogNormal, Weibull),
            effect in (e -> e, e -> (t -> e))

        score(θ) = logpdf(
            modify(family(θ[1], θ[2]), effect(θ[3]); link = identity), 0.0
        )
        @test score([2.0, 1.5, 0.3]) ≈ log(0.3)
        @test ForwardDiff.gradient(score, [2.0, 1.5, 0.3]) ≈ [0, 0, 1 / 0.3]
    end
end

@testitem "a matrix of hazard effects has a PMF for each reference date" begin
    using ModifiedDistributions: apply_hazard_effects
    using ForwardDiff

    # The first PMF has bins with no mass, the last has nothing left at the end.
    effects = [0.8 0.0 -1.5; 0.4 0.0 2.0; 0.0 0.0 0.3; -0.2 0.0 5.0]
    for pmf in (
            [0.0, 0.5, 0.0, 0.5], [0.2, 0.3, 0.3, 0.2], [0.5, 0.5, 0.0, 0.0],
        )
        together = apply_hazard_effects(pmf, effects)
        @test together ≈ stack(
            e -> apply_hazard_effects(pmf, e), eachcol(effects)
        )
        @test vec(sum(together; dims = 1)) ≈ ones(3)
    end
    # The baseline and the effects share one calculation.
    weights = [sin(i * j) for i in 1:4, j in 1:3]
    joint(x) = sum(
        weights .* apply_hazard_effects(x[1:4], reshape(x[5:16], 4, 3))
    )
    apart(x) = sum(
        sum(weights[:, j] .* apply_hazard_effects(x[1:4], x[(4j + 1):(4j + 4)]))
            for j in 1:3
    )
    x = [0.2; 0.3; 0.3; 0.2; vec(effects)]
    @test ForwardDiff.gradient(joint, x) ≈ ForwardDiff.gradient(apart, x)
    @test_throws "one entry per delay" apply_hazard_effects(
        ones(3) / 3, effects
    )
    @test size(apply_hazard_effects(ones(4) / 4, zeros(4, 0))) == (4, 0)

    # Effects by delay, place and date are a column for each place and date.
    effects = [0.3 * sin(2.0 * i + j - k) for i in 1:4, j in 1:2, k in 1:3]
    pmf = [0.2, 0.3, 0.3, 0.1]
    every = @inferred apply_hazard_effects(pmf, effects)
    @test size(every) == (4, 2, 3)
    for j in 1:2, k in 1:3
        @test every[:, j, k] == apply_hazard_effects(pmf, effects[:, j, k])
    end
    again = apply_hazard_effects(every, -effects)
    @test again ≈ repeat(pmf, 1, 2, 3)
    @test size(apply_hazard_effects(pmf, zeros(4, 0, 3))) == (4, 0, 3)
    @test_throws "one entry per delay" apply_hazard_effects(
        pmf, zeros(3, 2, 3)
    )
    @test_throws "the shape of the effects" apply_hazard_effects(
        every, zeros(4, 3, 2)
    )
    @test_throws "the shape of the effects" apply_hazard_effects(
        every, zeros(4)
    )
end

@testitem "effects keep the share that is reported" begin
    using ModifiedDistributions: apply_date_effects, apply_hazard_effects
    using ForwardDiff

    pmf, effects = [0.2, 0.3, 0.3, 0.2], [0.8, -0.4, 0.3, 5.0]
    whole = apply_hazard_effects(pmf, effects)
    @test sum(whole) ≈ 1
    for share in (0.6, 0.999, 1.0e-8, 1.0e-300)
        @test apply_hazard_effects(share .* pmf, effects) ≈ share .* whole
        @test apply_hazard_effects(share .* pmf, zeros(4)) ≈ share .* pmf
    end
    # The gradient in the share is the delay, and in the total it is one.
    weights = [1.0, -2.0, 0.5, 3.0]
    score(share) = sum(
        weights .* apply_hazard_effects(share .* pmf, effects)
    )
    @test ForwardDiff.derivative(score, 0.6) ≈ sum(weights .* whole)
    @test ForwardDiff.gradient(
        p -> sum(apply_hazard_effects(p, effects)), 0.6 .* pmf
    ) ≈ ones(4)

    # A tail moved to the last day is reported there.
    cut = [0.5, 0.3, 0.1]
    moved = [0.5, 0.3, 0.2]
    @test apply_hazard_effects(cut, zeros(3))[3] ≈ 0.1
    @test apply_hazard_effects(moved, zeros(3))[3] ≈ 0.2

    # Rounding is allowed in either size of number, and nothing more is.
    for T in (Float64, Float32)
        above = T.(pmf) .* (1 + 8 * eps(Float32))
        out = apply_hazard_effects(above, T.(effects))
        @test eltype(out) == T
        @test sum(out) ≈ sum(above)
        @test_throws "sum to" apply_hazard_effects(T.(pmf) .* T(1.1), effects)
    end
    some = [pmf zeros(4)]
    for masses in (zeros(4), Float64[])
        @test_throws "sum to zero" apply_hazard_effects(masses, zero(masses))
    end
    @test_throws "sum to zero" apply_hazard_effects(some, zeros(4, 2))
    @test_throws "sum to zero" apply_date_effects(some, zeros(5))
    @test all(isnan, apply_hazard_effects([0.5, NaN], zeros(2)))
end

@testitem "the reverse rule for hazard effects is the derivative" begin
    using ModifiedDistributions: apply_date_effects, _hazard_walk,
        _hazard_walk_back!, _logits_and_total, _NoLaw
    using ForwardDiff

    delays = (
        [0.4, 0.3, 0.2, 0.1], [0.0, 0.5, 0.0, 0.3], [0.5, 0.2, 0.0, 0.0],
        [0.6, 0.0, 0.0, 0.0], [1.0e-200, 0.3, 1.0e-12, 1.0e-200],
    )
    by_date = [0.2, -0.5, 0.4, -40.0, 0.7, 36.0, 0.1]
    closed = [-Inf, 0.3, -Inf, -Inf, -Inf, -Inf, 0.1]
    by_day = [0.3 * sin(2.0 * i + j) for i in 1:4, j in 1:4]
    weights = [sin(i * j) for i in 1:4, j in 1:4]
    for pmf in delays, effects in (by_date, closed, by_day)
        base = _logits_and_total(_NoLaw(), pmf)
        out = _hazard_walk(base, effects, 4)
        dbase, deffects = zero(base), zeros(size(effects))
        _hazard_walk_back!(dbase, deffects, out, weights)
        score(b, e) = sum(weights .* _hazard_walk(b, e, 4))
        # One minus a hazard close to one is known to about 1e-16.
        for (rule, plain) in (
                dbase => ForwardDiff.gradient(b -> score(b, effects), base),
                deffects => ForwardDiff.gradient(e -> score(base, e), effects),
            )
            @test rule ≈ plain rtol = 1.0e-10 atol = 1.0e-15
        end

        # Either can be left out, and the rule adds to what is there.
        only_base = copy(dbase)
        _hazard_walk_back!(only_base, nothing, out, weights)
        @test only_base ≈ 2 .* dbase
        only_effects = copy(deffects)
        _hazard_walk_back!(nothing, only_effects, out, weights)
        @test only_effects ≈ 2 .* deffects
    end

    # Finite differences agree away from a hazard that is fixed.
    pmf = first(delays)
    score(e) = sum(weights .* apply_date_effects(pmf, e))
    effects = [0.2, -0.5, 0.4, -4.0, 0.7, 3.0, 0.1]
    step = 1.0e-6
    differences = map(eachindex(effects)) do i
        up, down = copy(effects), copy(effects)
        up[i] += step
        down[i] -= step
        (score(up) - score(down)) / 2step
    end
    @test ForwardDiff.gradient(score, effects) ≈ differences rtol = 1.0e-6
    @test_throws "a column for each date" apply_date_effects(
        ones(3, 2) / 3, effects
    )
end

@testitem "a day that is certain stays so" begin
    using ModifiedDistributions: apply_date_effects, apply_hazard_effects
    using ForwardDiff

    # Nothing can come after day 1, whose hazard is one.
    pmf = [0.6, 0.4, 0.0]
    weights = [1.0, -2.0, 3.0]
    for effect in (-20.0, -36.0, -40.0, -800.0, 3.0, 800.0)
        effects = [0.0, effect, 0.0]
        @test apply_hazard_effects(pmf, effects) ≈ pmf rtol = 1.0e-15
        score(e) = sum(weights .* apply_hazard_effects(pmf, e))
        gradient = ForwardDiff.gradient(score, effects)
        @test gradient ≈ ForwardDiff.gradient(score, zeros(3))
        @test gradient[2] == 0
    end
    # A closed day holds its reports over to the next one that is open, and the
    # last one takes what is left.
    closed = -Inf
    @test apply_hazard_effects(pmf, [0, closed, 0]) ≈ [0.6, 0, 0.4]
    @test apply_hazard_effects(pmf, [closed, closed, closed]) ≈ [0, 0, 1]
    @test apply_hazard_effects([0.3, 0.7, 0, 0], [0, closed, 0, 0]) ≈
        [0.3, 0, 0.7, 0]
    @test apply_hazard_effects([0.3, 0.3, 0.4], [0, closed, 0]) ≈ [0.3, 0, 0.7]
    @test apply_hazard_effects([0.3, 0.3, 0.4], [0, Inf, 0]) ≈ [0.3, 0.7, 0]
    # A day with no chance keeps none, and the rest of the delay is unmoved.
    @test apply_hazard_effects([0.5, 0.0, 0.5], [0, 30.0, 0]) ≈ [0.5, 0, 0.5]
    @test apply_date_effects(pmf, [0, closed, 0, 0]) ≈ [0.6 0; 0 1; 0.4 0]
    # The first day is as without the closure, and the last takes the rest.
    slopes(effect) = map(1:3) do day
        ForwardDiff.gradient(
            p -> apply_hazard_effects(p, [0.1, effect, 0.2])[day], pmf
        )
    end
    before, shut, after = slopes(closed)
    @test before ≈ first(slopes(0.0))
    @test shut == zeros(3)
    @test after ≈ 1 .- before
end

@testitem "a delay for each date" begin
    using ModifiedDistributions: apply_date_effects, apply_hazard_effects

    pmfs = [0.2 0.5 0.1; 0.3 0.1 0.0; 0.3 0.0 0.2; 0.2 0.4 0.3]
    effects = [0.8 0.0 -1.5; 0.4 0.0 2.0; 0.0 0.0 0.3; -0.2 0.0 5.0]
    together = apply_hazard_effects(pmfs, effects)
    @test together ≈ stack(
        apply_hazard_effects(pmfs[:, t], effects[:, t]) for t in 1:3
    )
    @test sum(together; dims = 1) ≈ sum(pmfs; dims = 1)
    # Two effects can be added at once or one after the other.
    @test apply_hazard_effects(together, 2 .* effects) ≈
        apply_hazard_effects(pmfs, 3 .* effects)

    by_date = [0.1, -0.5, 0.0, 0.7, 1.2, -0.3]
    unrolled = [by_date[t + d] for d in 0:3, t in 1:3]
    for delay in (pmfs[:, 1], pmfs)
        @test apply_date_effects(delay, by_date) ==
            apply_hazard_effects(delay, unrolled)
    end
    @test apply_date_effects(pmfs, view([0.0; by_date], 2:7)) ==
        apply_date_effects(pmfs, by_date)

    @test_throws "a column for each date" apply_hazard_effects(
        pmfs, effects[:, 1:2]
    )
    @test_throws "a column for each date" apply_date_effects(pmfs, zeros(7))
    @test_throws "one entry per delay" apply_hazard_effects(
        pmfs, effects[1:3, :]
    )
    @test_throws "last delay of the last date" apply_date_effects(
        pmfs[:, 1], zeros(2)
    )
    @test size(apply_date_effects(pmfs[:, 1], zeros(3))) == (4, 0)
    @test apply_date_effects([0.4], [0.1, 0.2]) == [0.4 0.4]
end

@testitem "breaks past the end of the support leave the gradient alone" begin
    using Distributions, ForwardDiff

    for base in (
            θ -> Uniform(0.0, θ[1]), θ -> Beta(θ[1], 1.5),
            θ -> truncated(Normal(θ[1], 1.0); lower = 0.0, upper = 8.0),
        )
        law(θ, breaks) = modify(
            base(θ), piecewise_effect(;
                breaks, multipliers = [θ[2]; fill(1.4, length(breaks))]
            )
        )
        score(θ, breaks) = logpdf(law(θ, breaks), 0.6) +
            quantile(law(θ, breaks), 0.3)
        θ = [2.0, 0.7]
        near, far = [0.4], [0.4, 9.0, 1.0e4]
        @test score(θ, far) ≈ score(θ, near)
        expected = ForwardDiff.gradient(θ -> score(θ, near), θ)
        @test ForwardDiff.gradient(θ -> score(θ, far), θ) ≈ expected
    end
end

@testitem "a fitted value at its bound has the derivative of a step inwards" begin
    using Distributions, ForwardDiff
    using ModifiedDistributions: LogLink

    base, breaks, xs = Gamma(2.0, 1.0), [1.0, 2.0], [0.5, 1.5, 2.5]
    stepped(m) = modify(
        base, piecewise_effect(; breaks, multipliers = m); link = LogLink
    )
    # A step inwards from `x`, to second order.
    function slope(f, x, inwards, h = 1.0e-5)
        e = h * inwards
        return (4 * f(x + e) - f(x + 2e) - 3 * f(x)) / 2h
    end
    function agrees(f, x, inwards)
        by_ad = ForwardDiff.derivative(t -> f(x + t * inwards), 0.0)
        by_step = slope(f, x, inwards)
        return isapprox(by_ad, by_step; rtol = 1.0e-3, atol = 1.0e-6)
    end
    middle, last_one = [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]
    for f in (cdf, ccdf, logccdf, pdf), x in xs
        for m in ([0.5, 0.0, 0.3], [0.0, 0.0, 0.0])
            @test agrees(m -> f(stepped(m), x), m, middle)
        end
        @test agrees(m -> f(stepped(m), x), [0.5, 0.8, 0.0], last_one)
        for p in (0.0, 1.0)
            way = p == 0 ? 1.0 : -1.0
            @test agrees(p -> f(thin(base, p), x), p, way)
            @test agrees(p -> sum(f(thin(base, p), xs)), p, way)
            probs = [0.2, p, 0.4]
            @test agrees(p -> f(thin(base, breaks, p), x), probs, way * middle)
        end
    end
    @test agrees(m -> mean(stepped(m)), [0.5, 0.0, 0.3], middle)
    @test agrees(p -> invlogccdf(thin(base, p), -0.7), 1.0, -1.0)
    # The mass held jumps when a last multiplier leaves zero, so only the
    # others have a derivative.
    held(m) = occurrence_probability(stepped([m..., 0 * m[1]]))
    @test held([0.5, 0.8]) < 1
    @test ForwardDiff.gradient(held, [0.5, 0.8]) ≈
        ForwardDiff.gradient(m -> cdf(stepped([m; 0.3]), 2.0), [0.5, 0.8])
    # The value is the same when the last one is differentiated.
    seen = Ref(0.0)
    ForwardDiff.gradient([0.5, 0.8, 0.0]) do m
        mass = occurrence_probability(stepped(m))
        seen[] = ForwardDiff.value(mass)
        return mass
    end
    @test seen[] == held([0.5, 0.8])
    # A tail too small for a plain number stays exact.
    @test logccdf(thin(base, 1.0), 900.0) == logccdf(base, 900.0)
    @test logccdf(thin(base, 0.0), 900.0) == 0
end

@testitem "a hazard stays exact when hardly anything is left" begin
    using Distributions, ForwardDiff
    using ModifiedDistributions: apply_hazard_effects, delay_hazard

    # The same sums in enough digits to hold every term.
    function exact(f, x)
        return setprecision(BigFloat, 4_000) do
            Float64.(f(big.(x)))
        end
    end
    # Falls by a factor `exp(-rate)` a day, with the rest on the last day.
    function falling(rate, last_day)
        return [
            d == last_day ? exp(-rate * d) : exp(-rate * d) * -expm1(-rate)
                for d in 0:last_day
        ]
    end
    # With nothing left the hazard is one.
    function plain(pmf)
        return map(eachindex(pmf)) do d
            left = sum(pmf[d:end])
            left > 0 ? pmf[d] / left : one(left)
        end
    end

    # Rounding in the sum of a PMF is not mass beyond the grid.
    normal_days(μ, σ) = (p = pdf.(Normal(μ, σ), 0:19); p ./ sum(p))
    for μ in 1.0:0.7:6.0, σ in 0.3:0.1:1.0
        pmf = normal_days(μ, σ)
        @test delay_hazard(pmf) ≈ exact(plain, pmf) rtol = 1.0e-12
    end
    # Real mass beyond it still is.
    @test delay_hazard([0.5, 0.25]) == [0.5, 1.0]
    @test delay_hazard([0.5, 0.2, 0.1])[2] ≈ 0.4

    # The mass left runs through every size there is, and there is no jump
    # where the way it is worked out changes.
    for (T, rate, last_day) in ((Float64, 9.0, 90), (Float32, 1.0f0, 110))
        hazard = delay_hazard(T.(falling(rate, last_day)))
        left = T.(exp.(-rate .* (0:last_day)))
        ordinary = left .> floatmin(T) / eps(T)
        ordinary[end] = false
        @test hazard[ordinary] ≈ fill(T(-expm1(-rate)), count(ordinary))
        @test all(h -> 0 <= h <= 1, hazard)
        @test last(hazard) == 1
    end

    # First and second derivatives, with the mass left on the last day at an
    # ordinary size and on both sides of each change.
    wave(h) = sum(x * sin(1.7i) for (i, x) in enumerate(h))
    for last_day in (5, 25, 26, 42, 60, 77)
        score(r) = wave(delay_hazard(falling(r, last_day)))
        slope(r) = ForwardDiff.derivative(score, r)
        # The same hazard on every day but the last, where it is one.
        reference(r) = wave([fill(-expm1(-r), last_day); 1])
        reference_slope(r) = ForwardDiff.derivative(reference, r)
        @test slope(9.0) ≈ reference_slope(9.0) rtol = 1.0e-7
        @test ForwardDiff.derivative(slope, 9.0) ≈
            ForwardDiff.derivative(reference_slope, 9.0) rtol = 1.0e-5
    end

    # A count on a day with next to no mass before or after it still scores.
    pmf = falling(9.0, 60)
    moved = apply_hazard_effects(pmf, zeros(61))
    @test log.(moved[1:60]) ≈ log.(pmf[1:60]) rtol = 1.0e-10
end

@testitem "An additive effect on a law that is certain has a gradient" begin
    using Distributions
    using ForwardDiff: ForwardDiff

    law(θ) = modify(thin(Uniform(0.0, θ[1]), θ[2]), θ[3]; link = identity)
    past(θ) = cdf(law(θ), 10.0)
    @test past([2.5, 1.0, 0.7]) == 1
    # Missing out grows as `1 - θ[2]`, and the effect takes a share of it.
    @test ForwardDiff.gradient(past, [2.5, 1.0, 0.7]) ≈
        [0, exp(-0.7 * 2.5), 0]
    for f in (ccdf, logcdf)
        sign = f === ccdf ? -1 : 1
        @test ForwardDiff.gradient(θ -> f(law(θ), 10.0), [2.5, 1.0, 0.7]) ≈
            [0, sign * exp(-0.7 * 2.5), 0]
    end
    @test past([2.5, 0.6, 0.7]) ≈ 1 - 0.4 * exp(-0.7 * 2.5)
    @test cdf(law([2.5, 0.6, 0.7]), Inf) ≈ past([2.5, 0.6, 0.7])
end
