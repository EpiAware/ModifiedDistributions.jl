# Modifiers over a law with a point mass at an end of its support.

@testsnippet PointMasses begin
    using Distributions

    # A normal law with everything below 0 moved to 0 and everything above 2.5
    # moved to 2.5.
    base = censored(Normal(1.0, 1.0); lower = 0.0, upper = 2.5)
    p0 = cdf(Normal(1.0, 1.0), 0.0)
    p1 = ccdf(Normal(1.0, 1.0), 2.5)
    decay(t) = 0.3 * exp(-t)
    chance(t) = 0.5 + 0.3 * exp(-t)
    hazard_effect = piecewise_effect(;
        breaks = [1.2], multipliers = [0.7, 1.4]
    )
    modifiers = (
        "log" => modify(base, 0.4),
        "piecewise" => modify(base, hazard_effect),
        "additive" => modify(base, 0.3; link = identity),
        "negative additive" => modify(base, -0.1; link = identity),
        "log function" => modify(base, decay),
        "additive function" => modify(base, decay; link = identity),
        "affine" => affine(base; scale = 1 / 3, shift = 0.7),
        "log of affine" => modify(affine(base; scale = 2.0), 0.4),
        "thin" => thin(base, 0.6),
        "thin function" => thin(base, chance),
        "piecewise thin" => thin(base, [1.2], [0.6, 0.3]),
        "tilt" => tilt(base, -0.3),
        "gate" => gate(base, 0.0, 2.0),
    )
end

@testitem "the mass at the start of the support" setup = [PointMasses] begin
    # A hazard multiplied by `θ` keeps the survival to the power `θ`.
    @test cdf(modify(base, 0.4), 0.0) ≈ 1 - (1 - p0)^exp(0.4)
    @test cdf(modify(base, hazard_effect), 0.0) ≈ 1 - (1 - p0)^0.7
    @test cdf(modify(base, decay), 0.0) ≈ 1 - (1 - p0)^exp(0.3)
    # An added hazard has no mass of its own.
    @test cdf(modify(base, 0.3; link = identity), 0.0) ≈ p0
    @test cdf(modify(base, -0.1; link = identity), 0.0) ≈ p0
    @test cdf(modify(base, decay; link = identity), 0.0) ≈ p0
    @test cdf(affine(base; scale = 1 / 3, shift = 0.7), 0.7) ≈ p0
    cut = truncated(base; upper = 2.0)
    @test cdf(modify(cut, 0.4), 0.0) ≈ 1 - ccdf(cut, 0.0)^exp(0.4)
    # A weight counts the record twice and leaves the law alone.
    @test cdf(weight(base, 2.0), 0.0) ≈ p0
    @test logpdf(weight(base, 2.0), 0.0) ≈ 2 * log(p0)
    @test cdf(thin(base, 0.6), 0.0) ≈ 0.6 * p0
    @test cdf(thin(base, chance), 0.0) ≈ 0.8 * p0
    @test cdf(thin(base, [1.2], [0.6, 0.3]), 0.0) ≈ 0.6 * p0
end

@testitem "a law with masses at both ends agrees with itself" setup =
    [PointMasses] begin
    for (name, d) in modifiers
        @testset "$name" begin
            lo, hi = minimum(d), maximum(d)
            @test pdf(d, lo) ≈ cdf(d, lo)
            @test pdf(d, lo) > 0
            @test pdf(d, hi) ≈ cdf(d, hi) - cdf(d, hi - 1.0e-9) atol = 1.0e-7
            @test cdf(d, lo - 1.0e-6) == 0
            @test iszero(pdf(d, lo - 1.0e-6))
            xs = [lo, lo + 0.1, (lo + hi) / 2, hi]
            for x in xs
                @test cdf(d, x) + ccdf(d, x) ≈ 1
                @test exp(logcdf(d, x)) ≈ cdf(d, x)
                @test exp(logccdf(d, x)) ≈ ccdf(d, x) atol = 1.0e-12
                @test exp(logpdf(d, x)) ≈ pdf(d, x)
            end
            @test cdf(d, xs) ≈ map(x -> cdf(d, x), xs)
            @test logpdf(d, xs) ≈ map(x -> logpdf(d, x), xs)
            @test quantile(d, 0.5 * cdf(d, lo)) ≈ lo atol = 1.0e-12
        end
    end
end

@testitem "the masses of a cut or a shifted law are found" setup = [
    PointMasses,
] begin
    using QuadGK

    # Cutting at 2 leaves the mass at 0, and a shift moves both.
    whole = 1 - ccdf(Normal(1.0, 1.0), 2.0)
    for (law, masses, density, lo, hi) in (
            (
                truncated(base; upper = 2.0), [0.0 => p0 / whole],
                t -> pdf(Normal(1.0, 1.0), t) / whole, 0.0, 2.0,
            ),
            (
                base + 1.0, [1.0 => p0, 3.5 => p1],
                t -> pdf(Normal(2.0, 1.0), t), 1.0, 3.5,
            ),
        )
        total(f) = first(quadgk(t -> f(t) * density(t), lo, hi)) +
            sum(f(at) * mass for (at, mass) in masses)
        @test total(one) ≈ 1
        @test occurrence_probability(thin(law, chance)) ≈ total(chance)
        @test cdf(thin(law, chance), lo) ≈ chance(lo) * first(masses)[2]
        @test tilt(law, -0.3).logmgf ≈ log(total(t -> exp(-0.3 * t)))
    end
end

@testitem "a law with a scaled point mass is refused" setup = [
    PointMasses,
] begin
    # Distributions gives these the wrong probability at the mass.
    @test pdf(2.0 * base, 0.0) ≈ p0 / 2
    cut = truncated(2.0 * base; upper = 3.0)
    inside = 2.0 * affine(base; shift = 1.0)
    for law in (2.0 * base, -base, base / 2, cut, inside)
        for wrap in (
                d -> thin(d, 0.5), d -> thin(d, chance), d -> tilt(d, -0.3),
                d -> modify(d, 0.4), d -> weight(d, 2.0), affine, cumulative,
                d -> conditioned_on(d, x -> x > 0),
            )
            @test_throws "use `affine(d; scale, shift)`" wrap(law)
        end
    end
    # A shift alone is right, and so is a scale with no point mass.
    @test pdf(thin(base + 1.0, 0.5), 1.0) ≈ p0 / 2
    @test pdf(thin(2.0 * Weibull(1.5, 2.0), 0.5), 1.0) ≈
        pdf(Weibull(1.5, 4.0), 1.0) / 2
end

@testitem "draws of a law with point masses" setup = [PointMasses] begin
    using Random

    rng = Xoshiro(1)
    n = 40_000
    for (name, d) in modifiers
        @testset "$name" begin
            draws = [rand(rng, d) for _ in 1:n]
            for x in (minimum(d), (minimum(d) + maximum(d)) / 2)
                seen = count(t -> !ismissing(t) && t <= x, draws) / n
                @test seen ≈ cdf(d, x) atol = 0.012
            end
        end
    end
end

@testitem "moments with point masses" setup = [PointMasses] begin
    using Random, Statistics

    rng = Xoshiro(2)
    for name in ("log", "additive", "thin function", "piecewise thin", "tilt")
        d = Dict(modifiers)[name]
        draws = collect(skipmissing([rand(rng, d) for _ in 1:100_000]))
        @test mean(d) ≈ mean(draws) atol = 0.015
        @test var(d) ≈ var(draws) atol = 0.02
    end
end

@testitem "a break on a point mass" setup = [PointMasses] begin
    # The mass belongs to the segment that starts at the break.
    effect = piecewise_effect(;
        breaks = [0.0, 2.5], multipliers = [0.2, 2.0, 1.0]
    )
    @test pdf(modify(base, effect), 0.0) ≈ 1 - (1 - p0)^2.0
    d = thin(base, [0.0, 2.5], [0.2, 0.9, 0.5])
    @test pdf(d, 0.0) ≈ 0.9 * p0
    @test pdf(d, 2.5) ≈ 0.5 * p1
    @test cdf(d, 2.5) ≈ 0.9 * (1 - p1) + 0.5 * p1
    @test cdf(d, 1.0) + ccdf(d, 1.0) ≈ 1
    @test ccdf(d, 2.5) ≈ 1 - occurrence_probability(d)
end

@testitem "a tilt of a law that is mostly point mass" begin
    using Distributions, QuadGK

    # Most of the events fall on the upper end, on the lower end, or between.
    for μ in (-8.0, -3.0, 1.0, 3.5, 9.0), rate in (-2.6, -0.1, 0.4)
        inner = Normal(μ, 3.5)
        d = tilt(censored(inner; lower = 0.0, upper = 2.5), rate)
        spread, _ = quadgk(t -> exp(rate * t) * pdf(inner, t), 0.0, 2.5)
        normaliser = cdf(inner, 0.0) + spread + exp(2.5rate) * ccdf(inner, 2.5)
        @test d.logmgf ≈ log(normaliser)
        @test pdf(d, 0.0) ≈ cdf(inner, 0.0) / normaliser
        @test cdf(d, 1.0) + ccdf(d, 1.0) ≈ 1
    end
end
