@testitem "tilt: closed forms stay in their family" begin
    using ModifiedDistributions, Distributions

    d = tilt(Gamma(2.5, 2.0), -0.15)
    @test d isa Gamma
    @test shape(d) == 2.5
    @test scale(d) ≈ 2.0 / (1 + 0.15 * 2.0)
    @test tilt(Gamma(2.5, 2.0), 0.0) == Gamma(2.5, 2.0)

    e = tilt(Exponential(2.0), 0.1)
    @test e isa Exponential
    @test scale(e) ≈ 2.0 / (1 - 0.1 * 2.0)

    n = tilt(Normal(1.0, 0.5), 0.4)
    @test n isa Normal
    @test mean(n) ≈ 1.0 + 0.4 * 0.5^2
    @test std(n) == 0.5

    # The density is proportional to the base density times exp(rate * t).
    for t in (0.5, 2.0, 7.0)
        @test pdf(d, t) / pdf(Gamma(2.5, 2.0), t) / exp(-0.15 * t) ≈
            pdf(d, 1.0) / pdf(Gamma(2.5, 2.0), 1.0) / exp(-0.15)
    end

    # A rate at or above 1 / scale has no finite moment generating function.
    @test_throws "only for a rate below" tilt(Gamma(2.5, 2.0), 0.5)
    @test_throws "only for a rate below" tilt(Exponential(2.0), 0.5)
end

@testitem "Tilted: agrees with the closed form it generalises" begin
    using ModifiedDistributions, Distributions

    # `Tilted` over a base with an mgf must match the closed-form family.
    t = ModifiedDistributions.Tilted(Gamma(2.5, 2.0), -0.15)
    ref = tilt(Gamma(2.5, 2.0), -0.15)
    for x in (0.5, 2.0, 6.0, 15.0)
        @test logpdf(t, x) ≈ logpdf(ref, x)
        @test cdf(t, x) ≈ cdf(ref, x) rtol = 1.0e-6
    end
    for p in (0.1, 0.5, 0.9)
        @test quantile(t, p) ≈ quantile(ref, p) rtol = 1.0e-6
    end
    @test cdf(t, Inf) == 1.0
    @test cdf(t, 0.0) == 0.0
    @test logpdf(t, -1.0) == -Inf
end

@testitem "Tilted: a base with no closed-form mgf is normalised \
numerically" begin
    using ModifiedDistributions, Distributions, QuadGK, Random

    for base in (LogNormal(1.0, 0.5), Weibull(2.0, 3.0)), rate in (-0.15, 0.1)
        base isa LogNormal && rate > 0 && continue
        d = tilt(base, rate)
        @test d isa ModifiedDistributions.Tilted

        # Proper density, and the numeric normaliser matches an independent
        # integral.
        mass, _ = quadgk(x -> pdf(d, x), 0, Inf)
        @test mass ≈ 1.0 rtol = 1.0e-6
        m, _ = quadgk(x -> exp(rate * x) * pdf(base, x), 0, Inf)
        @test d.logmgf ≈ log(m) rtol = 1.0e-8

        # The cdf integrates the density, and the quantile inverts it.
        for x in (0.5, 2.0, 6.0)
            @test cdf(d, x) ≈ quadgk(y -> pdf(d, y), 0, x)[1] rtol = 1.0e-6
        end
        for p in (0.1, 0.5, 0.9)
            @test cdf(d, quantile(d, p)) ≈ p atol = 1.0e-7
        end
        @test ccdf(d, 2.0) ≈ 1 - cdf(d, 2.0)
        @test exp(logccdf(d, 2.0)) ≈ ccdf(d, 2.0)

        # The upper tail is integrated directly, so it keeps its relative
        # precision where `1 - cdf` has none left.
        far = quantile(d, 1 - 1.0e-9)
        @test ccdf(d, far) ≈ quadgk(y -> pdf(d, y), far, Inf)[1] rtol = 1.0e-5
        @test logccdf(d, 4 * far) ≈ log(ccdf(d, 4 * far)) > -Inf
        @test invlogccdf(d, log(0.3)) ≈ quantile(d, 0.7)

        # Draws follow the tilted law.
        xs = rand(MersenneTwister(1), d, 4_000)
        @test mean(xs) ≈ quadgk(x -> x * pdf(d, x), 0, Inf)[1] rtol = 0.05
    end
end

@testitem "Tilted: errors" begin
    using ModifiedDistributions, Distributions

    # A rate that makes E[exp(rate * T)] infinite.
    @test_throws "does not decay" tilt(LogNormal(1.0, 0.5), 0.1)
    @test_throws "does not decay" tilt(Weibull(0.5, 1.0), 0.1)

    # A discrete base is not tilted.
    for (bad, message) in (
            (Poisson(3.0), "defined for a continuous distribution"),
            (3.0, "cannot be a Number"),
        )
        @test_throws message ModifiedDistributions.Tilted(bad, 0.1)
    end
end

@testitem "Tilted: interface" begin
    using ModifiedDistributions, Distributions

    d = tilt(LogNormal(1.0, 0.5), -0.15)
    @test get_dist(d) == LogNormal(1.0, 0.5)
    @test params(d) == (1.0, 0.5, -0.15)
    @test minimum(d) == 0.0
    @test maximum(d) == Inf
    @test insupport(d, 2.0)
    @test !insupport(d, -1.0)
    @test occurrence_probability(d) == 1.0
    @test !is_defective(d)
    @test Distributions.value_support(typeof(d)) === Distributions.Continuous
    @test eltype(d) === Float64

    # A tilt of a wrapped law tilts the wrapper's density; an affine Gamma is a
    # Gamma, so the numeric normaliser can be checked against its mgf.
    a = tilt(affine(Gamma(2.0, 1.0); scale = 2.0), -0.1)
    @test a isa ModifiedDistributions.Tilted
    @test a.logmgf ≈ log(mgf(Gamma(2.0, 2.0), -0.1)) rtol = 1.0e-8
end

@testitem "a tilt that moves the density out of the bulk of its base" begin
    using ModifiedDistributions, Distributions

    # A narrow LogNormal, moved up to 45 standard deviations from its median.
    # The exact mean is the ratio of two sums over a fine grid.
    base = LogNormal(log(1000.0), 0.01)
    for rate in (-0.01, -0.5, -0.9, -5.0)
        d = tilt(base, rate)
        centre = quantile(d, 0.5)
        xs = range(centre - 100, centre + 100; length = 20_001)
        heights = logpdf.(base, xs) .+ rate .* xs
        f = exp.(heights .- maximum(heights))
        @test mean(d) ≈ sum(xs .* f) / sum(f) rtol = 1.0e-7
        @test cdf(d, 2000.0) ≈ 1.0
    end
    @test_throws "does not decay" tilt(base, 0.9)
end

@testitem "a tilted Uniform at any rate and place" begin
    using ModifiedDistributions, Distributions, ForwardDiff

    # The density on (0, 1) is `r exp(r t) / (exp(r) - 1)`.
    for r in (-400.0, -1.0, 1.0e-3, 50.0, 800.0), start in (0.0, 1000.0)
        d = tilt(Uniform(start, start + 1), r)
        exact = r > 0 ? log(r) + r * (0.6 - 1) - log(-expm1(-r)) :
            log(-r) + r * 0.6 - log(-expm1(r))
        @test logpdf(d, start + 0.6) ≈ exact rtol = 1.0e-6
        @test cdf(d, start + 0.6) ≈ exp(r * (0.6 - 1)) * expm1(-0.6 * r) /
            expm1(-r) rtol = 1.0e-6
    end
    @test logpdf(tilt(Uniform(0.0, 1.0), 0.0), 0.6) == 0.0
    # The slope in the rate at zero is the distance from the mean.
    @test ForwardDiff.derivative(
        r -> logpdf(tilt(Uniform(0.0, 1.0), r), 0.6), 0.0
    ) ≈ 0.1
end

@testitem "a tilted Uniform is the closed form of the integral" begin
    using ConvolvedDistributions: ExponentiallyTilted
    using Distributions
    using ModifiedDistributions: Tilted

    base = Uniform(1.0, 3.0)
    for r in (0.0, 1.0e-9, -1.0e-9, 1.2, -40.0)
        d, integral = tilt(base, r), Tilted(base, r)
        @test d === ExponentiallyTilted(1.0, 3.0, r)
        for x in (1.0, 1.02, 1.7, 2.9, 3.0)
            @test logpdf(d, x) ≈ logpdf(integral, x) atol = 1.0e-12
            @test cdf(d, x) ≈ cdf(integral, x) rtol = 1.0e-7
        end
        for p in (0.1, 0.5, 0.9)
            @test quantile(d, p) ≈ quantile(integral, p) rtol = 1.0e-7
        end
        @test mean(d) ≈ mean(integral) rtol = 1.0e-7
        @test var(d) ≈ var(integral) rtol = 1.0e-6
        # Tilts add up.
        @test params(tilt(d, 0.5)) == (1.0, 3.0, r + 0.5)
    end
end

@testitem "the normaliser of a strong tilt" begin
    using ModifiedDistributions, Distributions
    using ModifiedDistributions: _numeric_log_mgf

    # The gamma has a closed form to compare the numeric route with.
    for shape in (0.7, 2.0, 30.0), rate in (-1.0e4, -50.0, -0.1, 0.5, 0.99)
        base = Gamma(shape, 1.0)
        exact = -shape * log1p(-rate)
        @test _numeric_log_mgf(base, rate) ≈ exact rtol = 1.0e-7
    end
    # E[exp(r T)] of a Weibull with shape 2 is
    # 1 + r sqrt(pi) exp(r^2 / 4) cdf(Normal(), r / sqrt(2)).
    for rate in (-3.0, 0.5, 5.0, 40.0)
        exact = rate < 30 ?
            log1p(
                rate * sqrt(pi) * exp(rate^2 / 4) *
                cdf(Normal(), rate / sqrt(2))
            ) : log(rate * sqrt(pi)) + rate^2 / 4
        @test tilt(Weibull(2.0, 1.0), rate).logmgf ≈ exact rtol = 1.0e-10
    end
end

@testitem "a tail heavier than exponential cannot be tilted upwards" begin
    using ModifiedDistributions, Distributions

    for base in (LogNormal(0.0, 0.02), LogNormal(1.5, 0.3), Pareto(3.0, 1.0))
        for rate in (1.0e-3, 0.3, 40.0)
            @test_throws "truncate" tilt(base, rate)
        end
    end
    base = truncated(LogNormal(1.5, 0.3); upper = 60.0)
    @test cdf(tilt(base, 0.05), 60.0) ≈ 1
    # The slope of the log normaliser in the rate is the mean of the law.
    h = 1.0e-4
    slope = (tilt(base, 0.05 + h).logmgf - tilt(base, 0.05 - h).logmgf) / 2h
    @test mean(tilt(base, 0.05)) ≈ slope rtol = 1.0e-6
end

@testitem "nested tilts add their rates" begin
    using ModifiedDistributions, Distributions
    using ModifiedDistributions: get_rate

    base = LogNormal(1.5, 0.5)
    down = tilt(base, -0.12)
    twice = tilt(down, -0.08)
    @test get_dist(twice) === base
    @test get_rate(twice) ≈ -0.2
    @test logpdf(twice, 3.0) ≈ logpdf(tilt(base, -0.2), 3.0)

    # Undoing a tilt gives the base back, although the last rate is positive.
    back = tilt(down, 0.12)
    for x in (0.5, 4.0, 40.0)
        @test logpdf(back, x) ≈ logpdf(base, x)
        @test cdf(back, x) ≈ cdf(base, x)
    end
    @test_throws "truncate" tilt(down, 0.13)
end

@testitem "a tilt of a density with no upper limit at an end" begin
    using Distributions

    # `E[exp(rate * T)]` of a Beta is the series 1F1(a; a + b; rate).
    function log_mgf(a, b, rate)
        total = term = big(1.0)
        for n in 0:200
            term *= (big(a) + n) / (big(a) + b + n) * rate / (n + 1)
            total += term
        end
        return Float64(log(total))
    end
    # The density is infinite at the top, at the bottom and at both ends. A
    # shape of 0.05 puts a sixth of the mass closer to 1 than a `Float64` can.
    shapes = (
        (2.0, 0.5), (0.5, 2.0), (0.5, 0.5), (2.0, 0.05), (0.05, 2.0),
        (0.05, 0.05),
    )
    for (a, b) in shapes, rate in (-20.0, -1.0, 0.5, 8.0)
        base = Beta(a, b)
        d = tilt(base, rate)
        for x in (0.1, 0.4, 0.9)
            @test logpdf(d, x) ≈
                logpdf(base, x) + rate * x - log_mgf(a, b, rate) atol = 1.0e-9
        end
        @test cdf(d, 0.4) + ccdf(d, 0.4) ≈ 1 rtol = 1.0e-9
    end
    # A minimum other than zero has the same problem.
    shifted = tilt(affine(Gamma(0.3, 1.0); shift = 5.0), -0.1)
    @test logpdf(shifted, 6.0) ≈ logpdf(Gamma(0.3, 1.0), 1.0) - 0.1 +
        0.3 * log(1.1) atol = 1.0e-9
    # A parameter that is not a number is not hidden by this.
    @test_throws "finite moment generating function" tilt(
        LogNormal(NaN, 1.0; check_args = false), -1.0
    )
end

@testitem "a tilt of a shifted or scaled law" begin
    using Distributions

    # `affine` has no `mgf`, so its normaliser is a numeric integral.
    for inner in (LogNormal(0.5, 0.4), Beta(2.0, 3.0))
        for (scale, shift) in ((1.0, 2.0), (2.0, 0.0), (0.5, -1.0))
            d = tilt(scale * inner + shift, -0.4)
            expected = tilt(affine(inner; scale, shift), -0.4)
            @test d.logmgf ≈ expected.logmgf rtol = 1.0e-7
            for x in quantile.(d, (0.1, 0.5, 0.9))
                @test logpdf(d, x) ≈ logpdf(expected, x)
                @test cdf(d, x) ≈ cdf(expected, x)
            end
        end
    end
end

@testitem "the support of a shifted or scaled law" begin
    using Distributions

    for inner in (Uniform(1.0, 3.0), LogNormal(0.5, 0.4), Normal(1.0, 2.0))
        for scale in (2.0, 0.5, -1.5)
            law = scale * inner - 1.0
            d = modify(law, 0.4)
            ends = filter(isfinite, [extrema(law)...])
            for x in [ends; ends .- 0.1; ends .+ 0.1; 0.7; NaN; Inf; -Inf]
                @test insupport(d, x) == insupport(law, x)
            end
        end
    end
end
