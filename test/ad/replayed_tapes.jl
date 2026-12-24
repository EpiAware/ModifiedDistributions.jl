@testitem "A compiled tape follows a modified law to new parameters" tags = [
    :ad, :reversediff_compiled,
] begin
    using ForwardDiff: ForwardDiff
    using ModifiedDistributions
    using ModifiedDistributions.Distributions: Gamma, LogNormal, cdf, logpdf,
        quantile
    using ReverseDiff: ReverseDiff

    breaks = [1.0, 3.0]
    laws = (
        affine = θ -> affine(Gamma(θ[1], θ[2]); scale = θ[3], shift = θ[4]),
        weight = θ -> weight(Gamma(θ[1], θ[2]), θ[3]),
        thin = θ -> thin(Gamma(θ[1], θ[2]), θ[4]),
        thin_steps = θ -> thin(Gamma(θ[1], θ[2]), breaks, [0.2, θ[4], 0.5]),
        thin_function = θ -> thin(Gamma(θ[1], θ[2]), t -> 1 / (1 + t)),
        tilt = θ -> tilt(LogNormal(θ[1], θ[2]), -θ[3]),
        hazard = θ -> modify(Gamma(θ[1], θ[2]), θ[3] - 1),
        # Its hazard is cut off at zero at some of the points only.
        added_hazard = θ -> modify(
            Gamma(θ[1], θ[2]), θ[4] - 0.3; link = identity
        ),
        hazard_steps = θ -> modify(
            Gamma(θ[1], θ[2]),
            piecewise_effect(; breaks, multipliers = [1.0, θ[3], θ[4]])
        ),
        hazard_function = θ -> modify(
            Gamma(θ[1], θ[2]), t -> -0.1t; link = identity
        ),
        fitted_break = θ -> modify(
            Gamma(θ[1], θ[2]),
            piecewise_effect(; breaks = [θ[3]], multipliers = [1.0, θ[4]])
        ),
    )
    low_quantile(d, _) = quantile(d, 0.05)
    points = ([2.0, 1.0, 1.5, 0.4], [1.2, 0.5, 0.6, 0.1], [4.0, 0.3, 2.5, 0.9])
    x = 2.0
    for (name, law) in pairs(laws), f in (logpdf, cdf, low_quantile)
        name === :weight && f !== logpdf && continue
        target(θ) = f(law(θ), x)
        for recorded in points
            tape = ReverseDiff.compile(
                ReverseDiff.GradientTape(target, recorded)
            )
            for θ in points
                g = ReverseDiff.gradient!(similar(θ), tape, θ)
                @test g ≈ ForwardDiff.gradient(target, θ) rtol = 1.0e-6
            end
        end
    end
end

@testitem "A compiled tape follows the end of a support past the steps" tags = [
    :ad, :reversediff_compiled,
] begin
    using ForwardDiff: ForwardDiff
    using ModifiedDistributions
    using ModifiedDistributions.Distributions: Uniform, cdf, logpdf
    using ReverseDiff: ReverseDiff

    breaks = [1.0, 3.0]
    effect = piecewise_effect(; breaks, multipliers = [0.5, 1.5, 0.8])
    laws = (
        θ -> modify(Uniform(0.0, θ[1]), effect),
        θ -> thin(Uniform(0.0, θ[1]), breaks, [0.2, 0.5, 0.9]),
        θ -> thin(Uniform(0.0, θ[1]), t -> 1 / (1 + t)),
        θ -> tilt(Uniform(0.0, θ[1]), -0.4),
    )
    points = ([4.0], [2.5], [2.0], [6.0])
    for law in laws, f in (logpdf, cdf)
        target(θ) = f(law(θ), 2.2)
        for recorded in points
            tape = ReverseDiff.compile(
                ReverseDiff.GradientTape(target, recorded)
            )
            for θ in points
                g = ReverseDiff.gradient!(similar(θ), tape, θ)
                @test g ≈ ForwardDiff.gradient(target, θ)
            end
        end
    end
end

@testitem "A compiled tape follows the values a function captured" tags = [
    :ad, :reversediff_compiled,
] begin
    using ForwardDiff: ForwardDiff
    using ModifiedDistributions
    using ModifiedDistributions.Distributions: LogNormal, cdf, logpdf
    using ReverseDiff: ReverseDiff

    # The whole vector of parameters, one of them, one beside a plain number,
    # and one that a law inside another holds.
    laws = (
        θ -> modify(LogNormal(θ[1], 0.5), t -> -θ[2] * t; link = identity),
        θ -> (b = θ[2]; modify(LogNormal(1.0, 0.5), t -> b * sin(t))),
        θ -> (
            b = θ[2]; c = 0.7;
            thin(LogNormal(θ[1], 0.5), t -> exp(-b * t - c))
        ),
        θ -> affine(
            modify(LogNormal(θ[1], 0.5), t -> θ[2] * t; link = identity);
            scale = 1.5
        ),
        θ -> (
            v = [θ[2], 0.7]; i = 1; c = θ[1];
            thin(LogNormal(1.0, 0.5), t -> exp(-v[i] * t - v[2] - c / 9))
        ),
        θ -> (
            b = θ[2]; inner = t -> b * t;
            modify(LogNormal(θ[1], 0.5), t -> -inner(t); link = identity)
        ),
    )
    points = ([1.0, 0.2], [0.8, 0.4], [1.3, 0.1])
    for law in laws, f in (logpdf, cdf)
        target(θ) = f(law(θ), 2.0)
        for recorded in points
            tape = ReverseDiff.compile(
                ReverseDiff.GradientTape(target, recorded)
            )
            for θ in points
                g = ReverseDiff.gradient!(similar(θ), tape, θ)
                @test g ≈ ForwardDiff.gradient(target, θ) rtol = 1.0e-6
            end
        end
    end
end

@testitem "A compiled tape through a function of a fixed type throws" tags = [
    :ad, :reversediff_compiled,
] begin
    using ForwardDiff: ForwardDiff
    using ModifiedDistributions
    using ModifiedDistributions.Distributions: LogNormal, cdf
    using ReverseDiff: ReverseDiff

    struct Decay <: Function
        rate::Float64
    end
    (d::Decay)(t) = exp(-d.rate * t)
    target(θ) = cdf(thin(LogNormal(θ[1], θ[2]), Decay(0.3)), 2.0)
    θ = [1.0, 0.5]
    @test ReverseDiff.gradient(target, θ) ≈ ForwardDiff.gradient(target, θ)
    tape = ReverseDiff.compile(ReverseDiff.GradientTape(target, θ))
    @test_throws "AutoReverseDiff(compile = false)" ReverseDiff.gradient!(
        similar(θ), tape, [0.8, 0.4]
    )
end
