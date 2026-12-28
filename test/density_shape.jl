# The parts of a mixture and the width of the density, through each layer.

@testitem "a layer on a mixture gives its parts" begin
    using ConvolvedDistributions: ConvolvedDistributions, convolved,
        mixture_parts
    using Distributions
    using ModifiedDistributions: affine, modify, thin, tilt

    # A part this narrow is missed by an integral over the whole law.
    spike = truncated(Normal(4.5, 0.003); lower = 0.0)
    mixture = MixtureModel([spike, Gamma(3.0, 1.0)], [0.3, 0.7])
    narrow, wide = components(mixture)
    delay = Gamma(2.0, 1.5)
    layers = (
        d -> affine(d; scale = 2.0, shift = -1.0), d -> thin(d, 0.4),
        d -> thin(d, t -> exp(-0.1 * t)),
        d -> thin(d, [4.0], [0.2, 0.9]),
        d -> thin(affine(d; shift = 1.0), 0.4),
    )
    for layer in layers
        d = layer(mixture)
        parts = collect(mixture_parts(d))
        @test first.(parts) == [0.3, 0.7]
        for x in (1.0, 4.5, 8.0)
            @test sum(p * pdf(c, x) for (p, c) in parts) ≈ pdf(d, x)
        end
        for x in (6.0, 9.0)
            each = 0.3 * pdf(convolved(layer(narrow), delay), x) +
                0.7 * pdf(convolved(layer(wide), delay), x)
            @test pdf(convolved(d, delay), x) ≈ each rtol = 1.0e-6
        end
    end

    # A tilt changes the weights as well.
    d = tilt(mixture, 0.1)
    parts = mixture_parts(d)
    @test sum(first, parts) ≈ 1
    @test sum(p * pdf(c, 4.0) for (p, c) in parts) ≈ pdf(d, 4.0)
    @test sum(p * pdf(c, 4.501) for (p, c) in parts) ≈ pdf(d, 4.501)

    # At this rate the first law has no finite mean of `exp(rate * t)`, and the
    # normaliser of a mixture is exact.
    heavy = MixtureModel([Gamma(2.0, 4.0), Gamma(3.0, 1.0)], [0.3, 0.7])
    @test_throws DomainError tilt(heavy, 0.5)
    @test_throws DomainError tilt(2.0 * Gamma(2.0, 2.0) + 1.0, 0.5)
    @test exp(tilt(heavy, 0.1).logmgf) ≈
        0.3 * (1 - 0.4)^-2 + 0.7 * (1 - 0.1)^-3

    # A law that is no mixture is its own part, and so is one with an effect on
    # its hazard.
    laws = (
        (layer(wide) for layer in layers)..., tilt(LogNormal(), -0.1),
        modify(mixture, 0.3),
    )
    for law in laws
        @test mixture_parts(law) === ((1, law),)
    end
end

@testitem "the width of the density through each layer" begin
    using ConvolvedDistributions: density_scale
    using Distributions
    using ModifiedDistributions: affine, modify, piecewise_effect, thin, tilt,
        weight

    law = Gamma(2.0, 1.5)
    width = density_scale(law)
    @test width > 0
    @test density_scale(affine(law; scale = 2.0, shift = 1.0)) ≈ 2 * width
    kept = (
        weight(law, 3.0), thin(law, 0.4), thin(law, t -> 0.4),
        thin(law, [1.0], [0.2, 0.9]), tilt(truncated(law; upper = 9.0), 0.1),
        modify(law, -0.5), modify(law, -0.1; link = identity),
    )
    for d in kept
        @test density_scale(d) ≈ width
    end

    # An `Exponential` stays one under each of these, so its width is known.
    exponential = Exponential(2.0)
    of_rate(rate) = density_scale(Exponential(1 / rate))
    unit = density_scale(exponential) / 2
    @test of_rate(0.5) ≈ 2 * unit
    @test density_scale(modify(exponential, log(8.0))) ≈ of_rate(4.0)
    steps = piecewise_effect(; breaks = [1.0], multipliers = [0.5, 8.0])
    @test density_scale(modify(exponential, steps)) ≈ of_rate(4.0)
    for d in (
            modify(exponential, 3.5; link = identity),
            tilt(truncated(exponential; upper = 50.0), -3.5),
        )
        @test density_scale(d) ≈ of_rate(4.0)
    end

    # Not known: an infinite density away from zero, and an effect with no
    # width of its own.
    @test density_scale(affine(Gamma(0.5, 1.0); shift = 1.0)) == 0
    @test density_scale(affine(Gamma(0.5, 1.0); scale = 2.0)) > 0
    @test density_scale(modify(Uniform(0.0, 2.0), -0.5)) == 0
    @test density_scale(modify(law, t -> sin(t); link = identity)) == 0
end
