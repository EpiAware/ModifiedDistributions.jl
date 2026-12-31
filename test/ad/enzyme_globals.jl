@testitem "Enzyme takes untyped globals by keyword" tags = [
    :ad, :enzyme, :enzyme_reverse, :enzyme_forward,
] begin
    # A user's script has globals like these. Their types are not known where
    # they are used, and Enzyme can give a wrong gradient with no error if a
    # call that takes one by keyword is not inlined. A type on the keyword is
    # enough to stop that on Julia 1.12.
    using ModifiedDistributions
    using ModifiedDistributions.Distributions: Gamma, logpdf
    using Enzyme: Enzyme
    using ForwardDiff: ForwardDiff

    a_scale, a_shift, a_prob, a_link = 2.0, 0.5, 0.3, log
    some_breaks, some_multipliers = [1.0, 3.0], [0.5, 1.5, 0.7]
    delay(p) = Gamma(p[1], p[2])
    laws = (
        p -> affine(delay(p); shift = a_shift),
        p -> affine(delay(p); scale = a_scale),
        p -> affine(delay(p); scale = a_scale, shift = a_shift),
        p -> affine(weight(delay(p), 2.0); scale = a_scale, shift = a_shift),
        p -> conditioned_on(delay(p), <(5.0); prob = a_prob),
        p -> conditioned_on(weight(delay(p), 2.0), <(5.0); prob = a_prob),
        p -> modify(delay(p), 0.3; link = a_link),
        p -> modify(weight(delay(p), 2.0), 0.3; link = a_link),
        p -> modify(
            delay(p), piecewise_effect(;
                breaks = some_breaks, multipliers = some_multipliers
            )
        ),
    )
    x = [2.0, 1.5]
    for law in laws
        score(p) = logpdf(law(p), 4.0)
        reference = ForwardDiff.gradient(score, x)
        for mode in (Enzyme.Forward, Enzyme.Reverse)
            for with in (mode, Enzyme.set_runtime_activity(mode))
                gradient = only(
                    Enzyme.gradient(with, Enzyme.Const(score), x)
                )
                @test collect(gradient) ≈ reference rtol = 1.0e-8
            end
        end
    end
end

@testitem "Enzyme takes untyped global delays and effects" tags = [
    :ad, :enzyme, :enzyme_reverse, :enzyme_forward,
] begin
    using ModifiedDistributions: apply_date_effects, apply_hazard_effects
    using Enzyme: Enzyme
    using ForwardDiff: ForwardDiff

    a_delay, some_delays = [0.3, 0.2, 0.1], [0.3 0.5; 0.2 0.1; 0.1 0.2]
    an_effect, some_effects = [0.2, -0.4, 0.1], [0.2 0.3; -0.4 0.1; 0.1 0.5]
    dated = [0.2, -0.4, 0.1, 0.3]
    wave(p) = sum(p[i] * sin(1.7 * i) for i in eachindex(p))
    scores = (
        θ -> wave(apply_hazard_effects(a_delay, θ[1:3])),
        θ -> wave(apply_hazard_effects(θ[1:3], an_effect)),
        θ -> wave(apply_hazard_effects(a_delay, reshape(θ, 3, 2))),
        θ -> wave(apply_hazard_effects(θ[1:3], some_effects)),
        θ -> wave(apply_hazard_effects(some_delays, reshape(θ, 3, 2))),
        θ -> wave(apply_hazard_effects(reshape(θ, 3, 2), some_effects)),
        θ -> wave(apply_date_effects(a_delay, θ[1:4])),
        θ -> wave(apply_date_effects(θ[1:3], dated)),
        θ -> wave(apply_date_effects(some_delays, θ[1:4])),
        θ -> wave(apply_date_effects(reshape(θ, 3, 2), dated)),
    )
    x = [0.2, 0.3, 0.1, 0.25, 0.15, 0.3]
    for score in scores
        reference = ForwardDiff.gradient(score, x)
        for mode in (Enzyme.Forward, Enzyme.Reverse)
            with = Enzyme.set_runtime_activity(mode)
            gradient = only(Enzyme.gradient(with, Enzyme.Const(score), x))
            @test collect(gradient) ≈ reference rtol = 1.0e-8
        end
    end
end

@testitem "The rule for date effects leaves constant arrays as they are" tags = [
    :ad, :enzyme, :enzyme_reverse,
] begin
    using ModifiedDistributions: _hazard_walk
    using Enzyme: Enzyme, Active, BatchDuplicated, Const, Duplicated,
        autodiff, set_runtime_activity
    using ForwardDiff: ForwardDiff

    base, effects = [0.2, -0.4, 0.1, 0.9], [0.3 * sin(i) for i in 1:6]
    kept = copy(base)
    function score(base, effects)
        p = _hazard_walk(base, effects, 3)
        return sum(p[i] * sin(1.7 * i) for i in eachindex(p))
    end
    reference = ForwardDiff.gradient(e -> score(base, e), effects)

    # With runtime activity a constant is its own shadow.
    slope = zero(effects)
    autodiff(
        set_runtime_activity(Enzyme.Reverse), Const(score), Active,
        Duplicated(base, base), Duplicated(effects, slope)
    )
    @test slope ≈ reference
    @test base == kept

    # Two derivatives at once.
    slopes = (zero(effects), ones(6))
    autodiff(
        Enzyme.Reverse, Const(score), Active, Const(base),
        BatchDuplicated(effects, slopes)
    )
    @test slopes[1] ≈ reference
    @test slopes[2] ≈ 1 .+ reference
end
