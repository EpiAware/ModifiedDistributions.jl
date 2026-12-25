@testitem "get_scale / get_shift read the affine pair" begin
    using ModifiedDistributions, Distributions

    d = affine(LogNormal(1.5, 0.5); scale = 2.0, shift = 1.0)
    @test ModifiedDistributions.get_scale(d) == 2.0
    @test ModifiedDistributions.get_shift(d) == 1.0
    @inferred ModifiedDistributions.get_scale(d)
    @inferred ModifiedDistributions.get_shift(d)

    # Defaults thread through the constructor.
    d0 = affine(Normal(0.0, 1.0))
    @test ModifiedDistributions.get_scale(d0) == 1.0
    @test ModifiedDistributions.get_shift(d0) == 0.0
end

@testitem "get_weight reads the likelihood weight" begin
    using ModifiedDistributions, Distributions

    d = weight(Normal(2.0, 1.0), 10.0)
    @test ModifiedDistributions.get_weight(d) == 10.0
    @inferred ModifiedDistributions.get_weight(d)

    # A missing constructor weight surfaces as `missing`.
    dm = weight(Normal(2.0, 1.0))
    @test ismissing(ModifiedDistributions.get_weight(dm))
end

@testitem "get_effect / get_link read the hazard modification" begin
    using ModifiedDistributions, Distributions

    d = modify(LogNormal(1.5, 0.5), -log(2.0); link = log)
    @test ModifiedDistributions.get_effect(d) == -log(2.0)
    @test ModifiedDistributions.get_link(d) === ModifiedDistributions.LogLink
    @inferred ModifiedDistributions.get_effect(d)
    @inferred ModifiedDistributions.get_link(d)

    di = modify(LogNormal(1.5, 0.5), 0.2; link = identity)
    @test ModifiedDistributions.get_effect(di) == 0.2
    @test ModifiedDistributions.get_link(di) ===
        ModifiedDistributions.IdentityLink
end

@testitem "get_op / get_factor read the forward op" begin
    using ModifiedDistributions, Distributions

    td = thin(LogNormal(1.5, 0.5), 0.3)
    op = ModifiedDistributions.get_op(td)
    @test op isa ModifiedDistributions.ThinOp
    @test ModifiedDistributions.get_factor(td) == 0.3
    @inferred ModifiedDistributions.get_op(td)
    @inferred ModifiedDistributions.get_factor(td)

    # Only the outermost layer is read, and a non-thin layer gives `nothing`.
    @test ModifiedDistributions.get_factor(
        thin(thin(Gamma(2.0, 1.0), 0.4), 0.7)
    ) == 0.7
    @test ModifiedDistributions.get_factor(cumulative(td)) === nothing
    @test ModifiedDistributions.get_factor(series_transform(td, identity)) ===
        nothing
    @inferred ModifiedDistributions.get_factor(cumulative(td))

    cd = cumulative(Gamma(2.0, 1.0))
    cop = ModifiedDistributions.get_op(cd)
    @test cop isa ModifiedDistributions.CumulativeOp

    # The generic escape hatch carries its callable op verbatim.
    f = s -> 2.0 .* s
    gd = series_transform(Gamma(2.0, 1.0), f)
    @test ModifiedDistributions.get_op(gd) === f
end

@testitem "accessors round-trip the modifier data" begin
    using ModifiedDistributions, Distributions

    # Reconstructing a leaf from its accessors reproduces the original, the
    # downstream rebuild pattern the accessors exist to support.
    base = LogNormal(1.5, 0.5)

    a = affine(base; scale = 2.0, shift = 1.0)
    a2 = affine(
        get_dist(a); scale = ModifiedDistributions.get_scale(a),
        shift = ModifiedDistributions.get_shift(a)
    )
    @test logpdf(a2, 3.0) == logpdf(a, 3.0)

    m = modify(base, 0.4; link = identity)
    m2 = modify(
        get_dist(m), ModifiedDistributions.get_effect(m);
        link = ModifiedDistributions.get_link(m)
    )
    @test logpdf(m2, 3.0) == logpdf(m, 3.0)
end

@testitem "piecewise accessors read the breaks, multipliers and gate \
window" begin
    using ModifiedDistributions, Distributions

    d = modify(
        Weibull(1.5, 2.0),
        piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5])
    )
    @test ModifiedDistributions.get_breaks(d) == [1.0, 3.0]
    @test ModifiedDistributions.get_multipliers(d) == [1.0, 2.0, 0.5]

    g = gate(Weibull(1.5, 2.0), 1.0, 3.0)
    @test ModifiedDistributions.get_breaks(g) == [1.0, 3.0]
    @test ModifiedDistributions.get_multipliers(g) == [0.0, 1.0, 0.0]

    # Only a piecewise effect has breaks.
    scalar = modify(Weibull(1.5, 2.0), 0.3)
    @test_throws MethodError ModifiedDistributions.get_breaks(scalar)
    @test_throws MethodError ModifiedDistributions.get_multipliers(scalar)
end

@testitem "with_effect replaces the effect and keeps the base and link" begin
    using ModifiedDistributions, Distributions
    using LogExpFunctions: logit

    # A piecewise effect: a moved window changes the law, and putting the
    # original effect back restores it.
    g = gate(Weibull(1.5, 2.0), 1.0, 3.0)
    moved = ModifiedDistributions.with_effect(
        g,
        piecewise_effect(; breaks = [1.0, 4.0], multipliers = [0.0, 1.0, 0.0])
    )
    @test get_dist(moved) == get_dist(g)
    @test ModifiedDistributions.get_link(moved) ==
        ModifiedDistributions.get_link(g)
    @test ModifiedDistributions.get_breaks(moved) == [1.0, 4.0]
    @test occurrence_probability(moved) > occurrence_probability(g)
    back = ModifiedDistributions.with_effect(
        moved, ModifiedDistributions.get_effect(g)
    )
    @test logpdf(back, 2.0) == logpdf(g, 2.0)

    # A scalar effect, under its own link.
    m = modify(LogNormal(1.5, 0.5), 0.4; link = identity)
    m2 = ModifiedDistributions.with_effect(m, 0.7)
    @test ModifiedDistributions.get_effect(m2) == 0.7
    @test ModifiedDistributions.get_link(m2) ==
        ModifiedDistributions.get_link(m)

    # A per-bin effect on a discrete base.
    base = DiscreteNonParametric(collect(0:4), fill(0.2, 5))
    b = modify(base, [0.1, 0.2, -0.1, 0.3, 0.0]; link = logit)
    b2 = ModifiedDistributions.with_effect(b, zeros(5))
    @test ModifiedDistributions.get_effect(b2) == zeros(5)
end

@testitem "params lists a scalar effect and a per-bin effect vector" begin
    using ModifiedDistributions, Distributions
    using LogExpFunctions: logit

    # A per-bin effect is one vector parameter, so the type of `params` does
    # not depend on the number of bins.
    base = DiscreteNonParametric(collect(0:4), fill(0.2, 5))
    effect = [0.1, 0.2, -0.1, 0.3, 0.0]
    d = modify(base, effect; link = logit)
    @test params(d) == (params(base)..., effect)
    @inferred params(d)

    # A function effect has no parameters, and a piecewise effect is read
    # through its accessors.
    @test params(modify(Weibull(1.5, 2.0), t -> 0.1 * t)) ==
        params(Weibull(1.5, 2.0))
    @test params(gate(Weibull(1.5, 2.0), 1.0, 3.0)) == params(Weibull(1.5, 2.0))
end

@testitem "shift_effect re-origins a piecewise effect" begin
    using ModifiedDistributions, Distributions

    e = piecewise_effect(; breaks = [4.0, 6.0], multipliers = [1.0, 2.0, 0.5])
    shifted = ModifiedDistributions.shift_effect(e, 3.0)
    @test shifted.breaks == [1.0, 3.0]
    @test shifted.multipliers == e.multipliers

    # An origin at zero changes nothing.
    @test ModifiedDistributions.shift_effect(e, 0.0).breaks == e.breaks

    # Breaks at or before the origin are dropped, and the shifted effect starts
    # from the multiplier in force there.
    past_one = ModifiedDistributions.shift_effect(e, 5.0)
    @test past_one.breaks == [1.0]
    @test past_one.multipliers == [2.0, 0.5]
    on_break = ModifiedDistributions.shift_effect(e, 6.0)
    @test isempty(on_break.breaks)
    @test on_break.multipliers == [0.5]
    # What is left of a gate keeps its multipliers fixed, as any copy does.
    window = ModifiedDistributions.get_effect(gate(Gamma(2.0, 1.0), 4.0, 6.0))
    held = window.multipliers
    late = ModifiedDistributions.shift_effect(window, 5.0)
    @test late.multipliers == [1.0, 0.0]
    @test typeof(late.multipliers) == typeof(held) != typeof(e.multipliers)
    @test_throws "needs an origin" ModifiedDistributions.shift_effect(e, -1.0)

    # Age `a` after an origin at `s` sees the calendar effect at `a + s`.
    base = Weibull(1.5, 2.0)
    d = modify(base, ModifiedDistributions.shift_effect(e, 3.0))
    @test ModifiedDistributions.get_breaks(d) == [1.0, 3.0]
    @test cdf(d, 0.5) ≈ cdf(base, 0.5)
    @test cdf(d, 2.0) > cdf(modify(base, e), 2.0)
end
