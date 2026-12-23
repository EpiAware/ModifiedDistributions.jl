@testitem "map_params rebuilds each modifier around new parameters" begin
    using Distributions
    using EpiAwareADTools: map_params

    # Doubling every number, against the same law built from doubled numbers.
    base = Gamma(2.0, 1.0)
    twice = Gamma(4.0, 2.0)
    double(x) = 2x
    pairs = (
        affine(base; scale = 2.0, shift = 1.0) =>
            affine(twice; scale = 4.0, shift = 2.0),
        weight(base, 3.0) => weight(twice, 6.0),
        weight(base) => weight(twice),
        thin(base, 0.3) => thin(twice, 0.6),
        conditioned_on(base, >(1); prob = 0.4) =>
            conditioned_on(twice, >(1); prob = 0.8),
        modify(base, 0.5) => modify(twice, 1.0),
        modify(base, 0.5; link = identity) =>
            modify(twice, 1.0; link = identity),
        thin(affine(base; scale = 2.0), 0.3) =>
            thin(affine(twice; scale = 4.0), 0.6),
    )
    for (d, expected) in pairs
        @test map_params(double, d) == expected
        @test map_params(identity, d) == d
    end

    # Laws that hold what they worked out when they were built keep it.
    breaks, multipliers = [1.0, 3.0], [0.5, 1.5, 0.2]
    stored = (
        tilt(LogNormal(0.5, 0.4), -0.3),
        thin(base, t -> 1 / (1 + t)),
        thin(base, breaks, multipliers ./ 2),
        modify(base, piecewise_effect(; breaks, multipliers)),
        modify(base, sin; link = identity),
    )
    for d in stored
        same = map_params(identity, d)
        @test typeof(same) === typeof(d)
        @test logpdf(same, 1.5) == logpdf(d, 1.5)
        @test cdf(same, 4.0) == cdf(d, 4.0)
    end
    tilted = first(stored)
    @test map_params(double, tilted).logmgf == 2 * tilted.logmgf
end

@testitem "primal_distribution strips every modifier of AD numbers" begin
    using Distributions, ConvolvedDistributions
    using EpiAwareADTools: primal_distribution
    using ForwardDiff: Dual

    base = Gamma(2.0, 1.0)
    breaks, multipliers = [1.0, 3.0], [0.5, 1.5, 0.2]
    laws(dist, x) = (
        affine(dist; scale = 2x, shift = x),
        weight(dist, 3x),
        thin(dist, 0.3x),
        modify(dist, 0.5x),
        modify(dist, piecewise_effect(; breaks, multipliers = multipliers * x)),
        modify(dist, t -> x * sin(t); link = identity),
        tilt(LogNormal(0.5x, 0.4), -0.3x),
        thin(dist, t -> x / (1 + t)),
        thin(dist, breaks, multipliers * x / 2),
        thin(affine(dist; scale = 2x), 0.3x),
    )
    dual = Dual(1.0, 1.0)
    tracked = laws(Gamma(2dual, dual), dual)
    for (d, expected) in zip(tracked, laws(base, 1.0))
        stripped = primal_distribution(d)
        @test logpdf(stripped, 1.5) isa Float64
        @test logpdf(stripped, 1.5) ≈ logpdf(expected, 1.5)
        @test cdf(stripped, 4.0) ≈ cdf(expected, 4.0)
    end

    # A law from another package needs only its own `primal_distribution`.
    summed = modify(convolved(base, LogNormal(0.5, 0.4)), 0.5)
    @test logpdf(primal_distribution(summed), 3.0) == logpdf(summed, 3.0)
end
