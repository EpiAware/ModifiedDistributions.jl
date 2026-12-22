# Interface conformance over the modifier fixture registry.
#
# Every public modifier type appears in `modifier_fixtures()` at least once
# (each constructor form gets its own fixture), and the completeness meta-test
# below fails if a concrete `AbstractModifiedDistribution` subtype ships
# without joining the registry. Mirrors the fixture-registry pattern of
# CensoredDistributions' `test/interfaces.jl`.

@testsnippet ModifierFixtures begin
    using Distributions

    # One fixture per public constructor form: `d` the modifier and `x` an
    # in-support point to score. New modifiers must add a fixture here (the
    # completeness meta-test enforces it). `@testsnippet`s cannot `setup=`
    # each other, so `base` is threaded in from the shared `BaseDistFixture`
    # (`test/fixtures.jl`) rather than reconstructed here.
    function modifier_fixtures(base)
        return (
            (;
                name = "affine",
                d = affine(base; scale = 2.0, shift = 1.0), x = 5.0,
            ),
            (;
                name = "weight (constructor weight)",
                d = weight(base, 2.5), x = 2.0,
            ),
            (;
                name = "weight (missing weight)",
                d = weight(base), x = 2.0,
            ),
            (; name = "thin", d = thin(base, 0.3), x = 2.0),
            (; name = "cumulative", d = cumulative(base), x = 2.0),
            (;
                name = "series_transform (generic op)",
                d = series_transform(base, s -> 0.5 .* s),
                x = 2.0,
            ),
            (;
                name = "modify (log link)",
                d = modify(base, -log(2.0); link = log), x = 2.0,
            ),
            (;
                name = "modify (identity link)",
                d = modify(base, 0.2; link = identity), x = 2.0,
            ),
            (; name = "tilt", d = tilt(base, -0.1), x = 2.0),
            (;
                name = "conditioned_on",
                d = conditioned_on(base, t -> t > 1.0; prob = 0.6), x = 2.0,
            ),
            (;
                name = "thin (time-varying)",
                d = thin(base, t -> 0.8 * exp(-0.1 * t)), x = 2.0,
            ),
        )
    end
end

@testitem "modified interface conformance" setup = [
    ModifierFixtures, BaseDistFixture,
] begin
    using ModifiedDistributions.TestUtils: test_modified_interface

    # Run the one leaf-modifier checklist over the full fixture registry.
    # Each fixture's `@testset` records its own asserts.
    for fix in modifier_fixtures(base_dist())
        test_modified_interface(
            fix.d; name = fix.name, x = fix.x,
            has_cdf = !(fix.d isa ModifiedDistributions.ConditionedOn)
        )
    end
end

@testitem "fixture registry completeness" setup = [
    ModifierFixtures, BaseDistFixture,
] begin
    # Completeness meta-test: walk the package's public names, collect the
    # concrete subtypes of `AbstractModifiedDistribution`, and assert each has
    # at least one fixture. A new public modifier added without a fixture in
    # `modifier_fixtures()` fails here.
    fixtures = modifier_fixtures(base_dist())
    modifier_types = Any[]
    for n in names(ModifiedDistributions)
        isdefined(ModifiedDistributions, n) || continue
        T = getproperty(ModifiedDistributions, n)
        T isa Type || continue
        isabstracttype(T) && continue
        if T <: ModifiedDistributions.AbstractModifiedDistribution
            push!(modifier_types, T)
        end
    end
    @test Set(nameof.(modifier_types)) == Set(
        [
            :Affine, :ConditionedOn, :Modified, :Tilted, :TimeThinned,
            :Transformed, :Weighted,
        ]
    )
    for T in modifier_types
        @test any(fix -> fix.d isa T, fixtures)
    end
end

@testitem "roundtrip injection hook" setup = [BaseDistFixture] begin
    using Distributions
    using ModifiedDistributions.TestUtils: test_modified_interface

    # The `roundtrip` keyword injects a `(free, rewrap)` pair, standing in
    # for ComposedDistributions' `free_leaf` / `rewrap_leaf` verbs. A thin
    # leaf frees to its inner distribution and rewraps with the same factor.
    d = thin(base_dist(), 0.3)
    free = get_dist
    rewrap = (td, inner) -> thin(inner, 0.3)
    ts = test_modified_interface(d; x = 2.0, roundtrip = (free, rewrap))
    @test ts isa Test.AbstractTestSet

    # A weight leaf frees to its inner distribution and rewraps with the
    # same weight.
    dw = weight(base_dist(), 3.0)
    rewrap_w = (wd, inner) -> weight(inner, wd.weight)
    ts_w = test_modified_interface(dw; x = 2.0, roundtrip = (free, rewrap_w))
    @test ts_w isa Test.AbstractTestSet
end

@testitem "a truncated wrapper differentiates in every parameter" begin
    using Distributions, ForwardDiff
    using EpiAwareADTools: truncated_ad_safe

    # `truncated_ad_safe` stores its masses in the number type of the wrapped
    # law, so that type has to hold the derivatives.
    curve(c) = t -> 0.3 * c * exp(-t)
    piecewise(c) = piecewise_effect(;
        breaks = [1.0, 2.0], multipliers = [0.8, 1.3 * c, 0.7]
    )
    wrappers = (
        (d, c) -> affine(d; scale = c, shift = 0.3),
        (d, c) -> weight(d, c),
        (d, c) -> thin(d, 0.6 * c),
        (d, c) -> thin(d, [1.0, 2.0], [0.9, 0.5 * c, 0.7]),
        (d, c) -> thin(d, curve(c)),
        (d, c) -> tilt(d, -0.2 * c),
        (d, c) -> modify(d, 0.4 * c),
        (d, c) -> modify(d, -0.05 * c; link = identity),
        (d, c) -> modify(d, piecewise(c)),
        (d, c) -> modify(d, curve(c); link = log),
        (d, c) -> gate(d, 0.5 * c, 3.0),
        # Nested.
        (d, c) -> affine(modify(d, curve(c); link = log); shift = 0.1),
        (d, c) -> thin(tilt(d, -0.2 * c), 0.7),
        (d, c) -> tilt(modify(d, 0.3 * c), -0.2),
    )
    θ = [0.4, 0.6, 1.0]
    for wrap in wrappers
        function f(θ)
            wrapped = wrap(LogNormal(θ[1], θ[2]), θ[3])
            return logpdf(truncated_ad_safe(wrapped; upper = 2.5), 1.4)
        end
        steps = [1.0e-5 .* (1:3 .== i) for i in 1:3]
        reference = [(f(θ .+ h) - f(θ .- h)) / 2.0e-5 for h in steps]
        @test ForwardDiff.gradient(f, θ) ≈ reference rtol = 1.0e-6
    end
    # A plain wrapper keeps the type of the law inside.
    single = affine(Gamma(2.0f0, 1.0f0); scale = 2.0f0, shift = 1.0f0)
    @test Distributions.partype(single) === Float32
end
