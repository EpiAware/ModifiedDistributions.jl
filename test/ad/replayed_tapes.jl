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

@testitem "A compiled tape follows a choice inside the wrapped law" tags = [
    :ad, :reversediff_compiled,
] begin
    using ForwardDiff: ForwardDiff
    using ModifiedDistributions
    using ModifiedDistributions.Distributions: LogNormal, MixtureModel, Normal,
        Uniform, cdf, logccdf, logpdf, truncated
    using ReverseDiff: ReverseDiff, DiffResults

    breaks = [1.0, 3.0]
    effect = piecewise_effect(; breaks, multipliers = [0.5, 1.5, 0.8])
    wrappers = (
        d -> modify(d, effect), d -> modify(d, 0.3),
        d -> modify(d, 0.3; link = identity), d -> tilt(d, -0.4),
        d -> thin(d, breaks, [0.2, 0.5, 0.9]), d -> thin(d, t -> 1 / (1 + t)),
        d -> thin(d, 0.4), cumulative, d -> weight(d, 2.0),
        d -> affine(d; scale = 1.1),
        d -> conditioned_on(d, t -> t > 0.1; prob = 0.9),
    )
    # An end of the support, or the larger part of a mixture.
    bases = (
        θ -> Uniform(0.0, θ[1]),
        θ -> truncated(Normal(1.0, 1.0); lower = 0.0, upper = θ[1]),
        θ -> MixtureModel(LogNormal.([0.0, θ[1] / 3], 0.5), [0.5, 0.5]),
    )
    points = ([4.0], [2.5], [2.0], [6.0])
    calls = (
        (logpdf, 2.3), (logpdf, [0.5, 2.3]), (cdf, 2.3), (logccdf, [0.5, 2.3]),
    )
    for wrap in wrappers, base in bases, (f, xs) in calls
        d = wrap(base(points[1]))
        # Its density at one point is all it has.
        d isa ModifiedDistributions.ConditionedOn && (f, xs) !== calls[1] &&
            continue
        target(θ) = sum(f(wrap(base(θ)), xs))
        for recorded in points
            tape = ReverseDiff.compile(
                ReverseDiff.GradientTape(target, recorded)
            )
            for θ in points
                result = DiffResults.GradientResult(θ)
                ReverseDiff.gradient!(result, tape, θ)
                value = target(θ)
                @test DiffResults.value(result) ≈ value
                isfinite(value) || continue
                @test DiffResults.gradient(result) ≈
                    ForwardDiff.gradient(target, θ) rtol = 1.0e-6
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

@testitem "A compiled tape follows a hazard with nothing left" tags = [
    :ad, :reversediff_compiled,
] begin
    using ForwardDiff: ForwardDiff
    using ModifiedDistributions: apply_hazard_effects, delay_hazard
    using ReverseDiff: ReverseDiff

    # At the last rate the final days have a probability of zero.
    points = ([0.5, -1.0], [9.0, 0.3], [60.0, -2.0])
    pmf(rate) = [exp(-rate * d) * -expm1(-rate) for d in 0:20]
    wave(v) = sum(x * sin(1.7i) for (i, x) in enumerate(v))
    for target in (
            θ -> wave(delay_hazard(pmf(θ[1]))),
            θ -> wave(apply_hazard_effects(pmf(θ[1]), fill(θ[2], 21))),
        )
        for recorded in points
            tape = ReverseDiff.compile(
                ReverseDiff.GradientTape(target, recorded)
            )
            for θ in points
                g = ReverseDiff.gradient!(similar(θ), tape, θ)
                @test g ≈ ForwardDiff.gradient(target, θ) rtol = 1.0e-6 atol =
                    1.0e-12
            end
        end
    end
end

@testitem "A compiled tape follows a law to the edge of its range" tags = [
    :ad, :reversediff_compiled,
] begin
    using ForwardDiff: ForwardDiff
    using ModifiedDistributions
    using ModifiedDistributions.Distributions: Gamma, LogNormal, Normal,
        censored, logpdf, pdf, truncated
    using ReverseDiff: ReverseDiff, DiffResults

    # The mass at the upper end is in the far tail at the second point.
    mass(θ) = censored(Normal(θ[1], θ[2]); lower = 0.0, upper = 2.5)
    # The normaliser of the truncated law rounds differently on the tape.
    cut(θ) = truncated(LogNormal(θ[1], θ[2]); upper = 4.0)
    steps(θ) = modify(
        Gamma(2.0, 1.0), piecewise_effect(;
            breaks = [1.0, 2.0], multipliers = [θ[1], θ[2], θ[3]]
        )
    )
    far = ([2.5, 1.0, 0.1], [0.1, 0.1, 0.01])
    zeros = ([0.5, 0.2, 0.3], [0.5, 0.0, 0.0], [0.0, 0.0, 0.0])
    cases = [
        (θ -> logpdf(tilt(mass(θ), -θ[3]), 2.5), far),
        (θ -> logpdf(thin(mass(θ), [1.2], [θ[3], 0.9]), 2.5), far),
        (
            θ -> logpdf(modify(cut(θ), -θ[3]; link = identity), 4.0),
            ([3.0, 1.5, 0.6], [0.1, 0.05, 0.02]),
        ),
        ((θ -> pdf(steps(θ), x), zeros) for x in (0.5, 1.5, 2.5))...,
    ]
    for (target, points) in cases, recorded in points, θ in points
        tape = ReverseDiff.compile(ReverseDiff.GradientTape(target, recorded))
        result = ReverseDiff.gradient!(
            DiffResults.GradientResult(θ), tape, θ
        )
        @test DiffResults.value(result) ≈ target(θ)
        @test DiffResults.gradient(result) ≈ ForwardDiff.gradient(target, θ)
    end
end

@testitem "A tape goes through a sum of a law with a captured effect" tags = [
    :ad, :reversediff,
] begin
    using ADTypes: AutoReverseDiff
    using ConvolvedDistributions: convolved
    using DifferentiationInterface: gradient
    using Distributions: LogNormal, Uniform, cdf, pdf
    using ForwardDiff: ForwardDiff
    using ModifiedDistributions: modify
    using ReverseDiff: ReverseDiff

    # A function's own values are out of sight of the sum, so they are still on
    # the tape where the panels are placed.
    function f(θ)
        d = modify(LogNormal(θ[1], θ[2]), t -> θ[3] / (1 + t))
        total = convolved(d, Uniform(0.0, 1.0))
        return pdf(total, 3.0) + cdf(total, 4.0)
    end
    θ = [1.0, 0.5, 0.2]
    @test gradient(f, AutoReverseDiff(), θ) ≈ ForwardDiff.gradient(f, θ)
end
