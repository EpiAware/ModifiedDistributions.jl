# Vectors from a user that can hold several types, such as a `Vector{Real}`.
#
# Enzyme takes the value of a constant in such a vector for its derivative once
# the vector is copied, and gives no error. Where the package copies one it
# converts it, so Enzyme refuses it without runtime activity and is right with
# it. These are not scenarios of the registry, as that has every backend give a
# right answer.

@testmodule AbstractVectors begin
    using ADTypes: AutoForwardDiff
    using DifferentiationInterface: Constant, gradient
    using ForwardDiff: ForwardDiff
    using ModifiedDistributions
    using ModifiedDistributions: apply_date_effects, apply_hazard_effects,
        delay_hazard, hazard_to_pmf
    using ModifiedDistributions.Distributions: DiscreteNonParametric, LogNormal,
        cdf, logpdf, mean

    breaks, probs = [0.5, 2.0, 4.0], [0.5, 0.7, 0.9, 1.0]
    delay(p) = LogNormal(p[1], 0.5)
    masses(p) = [0.1 + 0.01 * p[1], 0.25 - 0.01 * p[1], 0.3, 0.2, 0.15]
    # A vector that the package copies, and a score of `p` and that vector.
    cases = (
        (
            [0.5, 0.7, 0.9, 1.0],
            (p, v) -> logpdf(thin(delay(p), breaks, v), 3.0),
        ),
        ([0.5, 2.0, 4.0], (p, v) -> logpdf(thin(delay(p), v, probs), 3.0)),
        ([0.5, 2.0, 4.0], (p, v) -> cdf(thin(delay(p), v, probs), 3.0)),
        ([0.5, 0.7, 0.9, 1.0], (p, v) -> cdf(thin(delay(p), breaks, v), 3.0)),
        ([0.5, 0.7, 0.9, 1.0], (p, v) -> mean(thin(delay(p), breaks, v))),
        (
            [1.0, 2.0, 0.5, 1.5], (p, v) -> logpdf(
                modify(delay(p), piecewise_effect(; breaks, multipliers = v)),
                3.0
            ),
        ),
        (
            [0.2, -0.1, 0.3, 0.1, 0.0], (p, v) -> logpdf(
                modify(
                    DiscreteNonParametric(0:4, masses(p)), v;
                    link = ModifiedDistributions.LogitLink
                ), 2
            ),
        ),
        ([0.1, 0.25, 0.3], (p, v) -> p[1] * sum(abs2, delay_hazard(v))),
        ([0.1, 0.25, 1.0], (p, v) -> p[1] * sum(abs2, hazard_to_pmf(v))),
    )
    # The effects of a delay go into a new array, and are not copied.
    uncopied = (
        (
            [0.2, -0.1, 0.3, 0.1, 0.0],
            (p, v) -> sum(abs2, apply_hazard_effects(masses(p), v)),
        ),
        (
            [0.2, -0.1, 0.3, 0.1, 0.0, 0.4],
            (p, v) -> sum(abs2, apply_date_effects(masses(p), v)),
        ),
    )
    # The vector is data, or one of its values is fitted.
    beside(score) = score
    inside(score) = function (p, v)
        own = copy(v)
        own[2] = v[2] * p[2]
        return score(p, own)
    end
    at = [1.0, 0.98]
    # The cases, by number, whose gradient a backend gets wrong.
    function wrong_cases(backend)
        all_cases = [(c, l) for c in cases for l in (beside, inside)]
        return findall(all_cases) do ((values, score), layout)
            f, vector = layout(score), convert(Vector{Real}, values)
            right = gradient(f, AutoForwardDiff(), at, Constant(vector))
            return !(gradient(f, backend, at, Constant(vector)) ≈ right)
        end
    end
    export cases, uncopied, beside, inside, at, wrong_cases
end

@testitem "Enzyme gives no wrong gradient of an abstract vector" tags = [
    :ad, :enzyme, :enzyme_reverse, :enzyme_forward,
] setup = [AbstractVectors] begin
    using ADTypes: AutoEnzyme, AutoForwardDiff
    using DifferentiationInterface: Constant, gradient
    using Enzyme: Enzyme
    using ForwardDiff: ForwardDiff

    refusal = Enzyme.Compiler.EnzymeRuntimeActivityError
    for (values, score) in cases, layout in (beside, inside)
        f = layout(score)
        vector = convert(Vector{Real}, values)
        right = gradient(f, AutoForwardDiff(), at, Constant(vector))
        for mode in (Enzyme.Forward, Enzyme.Reverse)
            allowed = AutoEnzyme(; mode = Enzyme.set_runtime_activity(mode))
            @test gradient(f, allowed, at, Constant(vector)) ≈ right
            strict = AutoEnzyme(; mode)
            @test_throws refusal gradient(f, strict, at, Constant(vector))
            # A gradient leaves the constants as they were.
            @test vector == values
            # The same with a vector of one type.
            layout === beside || continue
            @test gradient(f, strict, at, Constant(values)) ≈ right
        end
    end
end

@testitem "Enzyme takes abstract effects of a delay" tags = [
    :ad, :enzyme, :enzyme_reverse, :enzyme_forward,
] setup = [AbstractVectors] begin
    using ADTypes: AutoEnzyme, AutoForwardDiff
    using DifferentiationInterface: Constant, gradient
    using Enzyme: Enzyme
    using ForwardDiff: ForwardDiff

    for (values, score) in uncopied, T in (Real, Union{Missing, Float64})
        vector = convert(Vector{T}, values)
        right = gradient(score, AutoForwardDiff(), at, Constant(values))
        for mode in (Enzyme.Forward, Enzyme.Reverse)
            # On Julia 1.12 Enzyme refuses an array that could hold `missing`
            # in reverse. The type of the result has it too, and taking it out
            # would make a wrong gradient on 1.13 where a value is fitted.
            refused = VERSION < v"1.13-" && mode === Enzyme.Reverse &&
                T !== Real
            for with in (mode, Enzyme.set_runtime_activity(mode))
                backend = AutoEnzyme(; mode = with)
                if refused
                    @test_throws Enzyme.Compiler.EnzymeNoTypeError gradient(
                        score, backend, at, Constant(vector)
                    )
                else
                    found = gradient(score, backend, at, Constant(vector))
                    @test found ≈ right
                end
            end
        end
    end
end

@testitem "Enzyme takes a hazard that could be missing" tags = [
    :ad, :enzyme, :enzyme_reverse, :enzyme_forward,
] begin
    using ADTypes: AutoEnzyme
    using DifferentiationInterface: Constant, gradient
    using Enzyme: Enzyme
    using ModifiedDistributions: delay_hazard

    score(p, v) = p[1] * sum(abs2, delay_hazard(v))
    pmf = Union{Missing, Float64}[0.1, 0.25, 0.3]
    right = [sum(abs2, delay_hazard([0.1, 0.25, 0.3]))]
    for mode in (Enzyme.Forward, Enzyme.Reverse)
        for with in (mode, Enzyme.set_runtime_activity(mode))
            backend = AutoEnzyme(; mode = with)
            @test gradient(score, backend, [1.0], Constant(pmf)) ≈ right
        end
    end
end

@testitem "Mooncake reverse takes an abstract vector" tags = [
    :ad, :mooncake, :mooncake_reverse,
] setup = [AbstractVectors] begin
    using ADTypes: AutoMooncake
    using Mooncake: Mooncake

    @test isempty(wrong_cases(AutoMooncake(; config = nothing)))
end

@testitem "Mooncake forward takes an abstract vector" tags = [
    :ad, :mooncake, :mooncake_forward,
] setup = [AbstractVectors] begin
    using ADTypes: AutoMooncakeForward
    using Mooncake: Mooncake

    @test isempty(wrong_cases(AutoMooncakeForward()))
end

@testitem "ReverseDiff takes an abstract vector" tags = [
    :ad, :reversediff,
] setup = [AbstractVectors] begin
    using ADTypes: AutoReverseDiff
    using ReverseDiff: ReverseDiff

    @test isempty(wrong_cases(AutoReverseDiff()))
end

@testitem "Compiled ReverseDiff takes an abstract vector" tags = [
    :ad, :reversediff_compiled,
] setup = [AbstractVectors] begin
    using ADTypes: AutoReverseDiff
    using ReverseDiff: ReverseDiff

    @test isempty(wrong_cases(AutoReverseDiff(; compile = true)))
end
