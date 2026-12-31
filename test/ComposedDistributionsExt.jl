# Modifiers with ComposedDistributions: a modifier on a whole tree, and a
# modified law as a leaf of one.

@testsnippet ModifiedTrees begin
    using ComposedDistributions, Distributions
    using ComposedDistributions: Parallel, Sequential, event, free_leaf
    using ModifiedDistributions: IdentityLink, LogitLink, get_dist

    delay, other = Gamma(2.0, 1.0), LogNormal(0.5, 0.4)
    chain = sequential(:onset_admit => delay, :admit_death => other)
    chance(t) = 0.9 * exp(-0.1t)
    steps = piecewise_effect(;
        breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5]
    )
    starts_shut = piecewise_effect(;
        breaks = [1.0, 3.0], multipliers = [0.0, 2.0, 0.0]
    )
    shifted(d) = affine(d; scale = 2.0, shift = 1.0)
    # Each modifier, and the names of its own parameters on a leaf.
    modifiers = (
        "affine" => (shifted, (:scale, :shift)),
        "weight" => (d -> weight(d, 5.0), ()),
        "missing weight" => (weight, ()),
        "thin" => (d -> thin(d, 0.3), (:thin,)),
        "thin by a function" => (d -> thin(d, chance), ()),
        "stepped thin" => (
            d -> thin(d, [2.0], [0.3, 0.9]),
            (:thin_breaks_1, :thin_prob_1, :thin_prob_2),
        ),
        "cumulative" => (cumulative, ()),
        "series" => (d -> series_transform(d, sum), ()),
        "hazard" => (d -> modify(d, -0.7), (:effect,)),
        "added hazard" => (
            d -> modify(d, 0.2; link = identity), (:effect,),
        ),
    )
    # The same law, where `==` cannot compare arrays.
    function same(a, b)
        return typeof(a) === typeof(b) && all((1.5, 3.0)) do x
            isequal(logpdf(a, x), logpdf(b, x)) && pdf(a, x) == pdf(b, x)
        end
    end
    function parameters(tree)
        table = composed_to_table(tree)
        return table.param[findall(==(:param), table.role)]
    end
end

@testitem "a modifier on a chain changes its observed total" setup = [
    ModifiedTrees,
] begin
    total = observed_distribution(chain)
    for (name, (change, _)) in modifiers
        @testset "$name" begin
            d, expected = change(chain), change(total)
            @test typeof(d) === typeof(expected)
            @test logpdf(d, 3.0) ≈ logpdf(expected, 3.0)
            @test ccdf(d, 3.0) ≈ ccdf(expected, 3.0)
            @test logpdf(d, [2.0, 3.0]) ≈ [logpdf(d, x) for x in (2.0, 3.0)]
        end
    end
    @test logpdf(weight(chain), (value = 3.0, weight = 2.0)) ≈
        2 * logpdf(total, 3.0)
    each = weight(chain, [2.0, 3.0])
    @test each isa Product
    @test logpdf(each, [3.0, 3.5]) ≈
        2 * logpdf(total, 3.0) + 3 * logpdf(total, 3.5)
    @test_throws "must be in [0, 1]" thin(chain, 1.5)

    # A node with one observed time is a law already.
    split = resolve(:death => (delay, 0.3), :disch => other)
    @test get_dist(weight(split, 4.0)) === get_dist(thin(split, 0.5)) === split
end

@testitem "a modifier on a Parallel changes every branch" setup = [
    ModifiedTrees,
] begin
    using ComposedDistributions: component_names

    both = parallel(:chain => chain, :direct => delay)
    for (name, (change, _)) in modifiers
        @testset "$name" begin
            d = change(both)
            @test d isa Parallel
            @test component_names(d) == (:chain, :direct)
            @test same(event(d, :chain), change(chain))
            @test same(event(d, :direct), change(delay))
        end
    end
    pair = parallel(:admit => delay, :notif => other)
    @test logpdf(weight(pair, 5.0), [3.0, 2.5]) ≈
        5 * (logpdf(delay, 3.0) + logpdf(other, 2.5))
    # Weights for each record have no single branch to go to.
    @test_throws "not defined for a Parallel" weight(pair, [2.0, 3.0])
end

@testitem "a modified leaf is taken apart and put back" setup = [
    ModifiedTrees,
] begin
    using ComposedDistributions: extra_leaf_params, from_table, node_attributes,
        rewrap_leaf, set_extra_leaf_params, uncertain_specs

    leaves = (
        (change(delay) => own for (_, (change, own)) in modifiers)...,
        modify(delay, sin) => (),
        modify(delay, steps) => (
            :breaks_1, :breaks_2, :multiplier_1, :multiplier_2, :multiplier_3,
        ),
        modify(delay, starts_shut) => (
            :breaks_1, :breaks_2, :multiplier_1, :multiplier_2, :multiplier_3,
        ),
        # A gate has only its window.
        gate(delay, 1.0, 3.0) => (:breaks_1, :breaks_2),
        ModifiedDistributions.Tilted(delay, 0.2) => (:rate,),
        thin(thin(delay, 0.4), 0.7) => (:thin_1, :thin_2),
        shifted(thin(thin(thin(delay, 0.2), 0.4), 0.7)) =>
            (:scale, :shift, :thin_1, :thin_2, :thin_3),
        weight(thin(delay, 0.3), 2.0) => (:thin,),
        weight(weight(delay, 2.0), 3.0) => (),
    )
    for (leaf, own) in leaves
        @testset "$(typeof(leaf))" begin
            @test free_leaf(leaf) == delay
            @test Tuple(keys(extra_leaf_params(leaf))) == own
            @test same(set_extra_leaf_params(leaf, (;)), leaf)
            new = rewrap_leaf(leaf, Gamma(3.0, 1.5))
            @test free_leaf(new) == Gamma(3.0, 1.5)
            @test same(rewrap_leaf(new, delay), leaf)
            tree = compose((a = leaf, b = other))
            @test parameters(tree) == [:alpha, :theta, own..., :mu, :sigma]
            @test same(event(compose(composed_to_table(tree)), :a), leaf)
        end
    end

    # A prior on the delay is seen through a modifier. One that integrates over
    # the delay needs its values first, so the prior goes outside it.
    unsure = uncertain(delay; alpha = ComposedDistributions.pool(:g))
    for name in ("affine", "weight", "thin", "hazard")
        leaf = first(Dict(modifiers)[name])(unsure)
        @test has_uncertain(leaf)
        @test uncertain_specs(leaf) == unsure.specs
    end

    # What a layer holds is a row of its own, and rebuilds it.
    for (leaf, held) in (
            shifted(delay) => (; scale = 2.0, shift = 1.0),
            weight(delay, 5.0) => (; weight = 5.0),
            modify(delay, 0.5) =>
                (; effect = 0.5, link = ModifiedDistributions.LogLink),
            thin(delay, chance) => (; prob = chance),
        )
        @test node_attributes(leaf) === held
        layer = Base.typename(typeof(leaf)).wrapper
        @test from_table(layer, delay, held) == leaf
    end
    @test ismissing(node_attributes(weight(delay)).weight)

    supports = map(v -> v.support, extra_leaf_params(shifted(delay)))
    @test supports == (scale = (0.0, Inf), shift = (-Inf, Inf))
    @test extra_leaf_params(thin(delay, 0.3)).thin ==
        (value = 0.3, support = (0.0, 1.0))
    # New values reach every layer.
    reset = set_extra_leaf_params(
        shifted(thin(delay, 0.4)), (thin = 0.9, scale = 3.0, shift = 0.5)
    )
    @test reset == affine(thin(delay, 0.9); scale = 3.0, shift = 0.5)
    @test set_extra_leaf_params(weight(thin(delay, 0.4), 2.0), (thin = 0.9,)) ==
        weight(thin(delay, 0.9), 2.0)
    # A shared leaf is still shared under a modifier.
    tagged = ComposedDistributions.shared(:inc, delay)
    for change in (shifted, d -> thin(d, 0.3), d -> weight(d, 0.5))
        @test ComposedDistributions.shared_tag(change(tagged)) == :inc
    end
end

@testitem "modified leaves meet the checks of ComposedDistributions" setup = [
    ModifiedTrees,
] begin
    using ComposedDistributions.TestUtils: test_leaf_protocol_completeness,
        test_sampling_consistency

    # A hazard needs a law that is known to be continuous, which a shared one
    # is not.
    for name in ("affine", "weight", "thin", "cumulative")
        change = first(Dict(modifiers)[name])
        test_leaf_protocol_completeness(change; name)
    end
    # A `gate` can have no event, and a conditioned law has no `cdf`, so their
    # own tests check their draws.
    for law in (
            shifted(delay), affine(Poisson(3.0); scale = 0.5),
            weight(delay, 2.0), modify(delay, 0.5), modify(delay, steps),
            modify(
                Binomial(4, 0.5), [0.1, 0.2, -0.1, 0.3, 0.0]; link = LogitLink
            ),
            tilt(Uniform(0.0, 3.0), 0.7),
        )
        test_sampling_consistency(law)
    end
end

@testitem "a modifier's own parameters can take priors" setup = [
    ModifiedTrees,
] begin
    using ComposedDistributions: flat_dimension, flatten, reconstruct,
        unflatten, update
    using ModifiedDistributions: Tilted, get_breaks, get_effect, get_factor,
        get_multipliers, get_prob, get_rate, get_scale, get_shift

    prior = Uniform(0.0, 4.0)
    share = Beta(2.0, 2.0)
    window = gate(delay, 1.0, 3.0)
    stepped(m) = modify(
        delay,
        piecewise_effect(; breaks = [1.0, 3.0], multipliers = collect(m))
    )
    bins = modify(
        Binomial(4, 0.5), [0.1, 0.2, -0.1, 0.3, 0.0]; link = LogitLink
    )
    cases = (
        (
            shifted(delay), (; alpha = prior, scale = prior, shift = prior),
            [3.0, 1.5, 0.5], d -> (d.dist.α, get_scale(d), get_shift(d)),
            (3.0, 1.5, 0.5),
        ),
        (
            weight(delay, 5.0), (; alpha = prior), [3.0],
            d -> (d.dist.α, d.weight), (3.0, 5.0),
        ),
        (
            cumulative(delay), (; theta = prior), [3.0], d -> d.dist.θ, 3.0,
        ),
        (
            thin(delay, chance), (; alpha = prior), [3.0],
            d -> (d.dist.α, get_prob(d)), (3.0, chance),
        ),
        # The outer thin is the first.
        (
            thin(thin(delay, 0.5), 0.4), (; thin_1 = share, thin_2 = share),
            [0.2, 0.9], d -> (get_factor(d), get_factor(get_dist(d))),
            (0.2, 0.9),
        ),
        (
            thin(shifted(delay), 0.6), (; thin = share, shift = prior),
            [0.3, 2.0],
            d -> (
                get_factor(d), get_shift(get_dist(d)), get_scale(get_dist(d)),
            ), (0.3, 2.0, 2.0),
        ),
        (Tilted(delay, 0.2), (; rate = prior), [0.1], get_rate, 0.1),
        (modify(delay, 0.3), (; effect = prior), [0.7], get_effect, 0.7),
        (
            bins, (; effect_2 = prior, effect_5 = prior), [0.7, 0.4],
            get_effect, [0.1, 0.7, -0.1, 0.3, 0.4],
        ),
        (
            window, (; breaks_1 = prior, breaks_2 = prior), [1.2, 3.1],
            d -> (get_breaks(d), get_multipliers(d)),
            ([1.2, 3.1], [0.0, 1.0, 0.0]),
        ),
        (
            modify(delay, steps), (; multiplier_2 = prior), [1.5],
            get_multipliers, [1.0, 1.5, 0.5],
        ),
        # A multiplier keeps the number of its segment when one of them is zero.
        (
            (
                stepped(k == zero_at ? 0.0 : Float64(k) for k in 1:3),
                NamedTuple{(Symbol(:multiplier_, i),)}((prior,)), [1.5],
                get_multipliers,
                [k == i ? 1.5 : k == zero_at ? 0.0 : Float64(k) for k in 1:3],
            ) for zero_at in 1:3 for i in 1:3
        )...,
        (
            thin(delay, [1.0, 3.0], [0.2, 0.8, 0.5]),
            (; thin_breaks_1 = prior, thin_prob_2 = share), [1.2, 0.6],
            d -> (get_breaks(d), get_prob(d).probabilities),
            ([1.2, 3.0], [0.2, 0.6, 0.5]),
        ),
    )
    for (leaf, priors, values, read, expected) in cases
        @testset "$(typeof(leaf))" begin
            tree = compose((onset = uncertain(leaf; priors...),))
            @test flat_dimension(tree) == length(values)
            named = unflatten(tree, values)
            @test flatten(tree, named) == values
            @test read(event(reconstruct(tree, values), :onset)) == expected
            @test read(event(update(tree, named), :onset)) == expected
        end
    end
end

@testitem "a thin keeps its share when the delay changes" setup = [
    ModifiedTrees,
] begin
    using ComposedDistributions: extra_leaf_params, update
    using Random

    share(tree) = extra_leaf_params(event(tree, :cases)).thin.value
    prior = LogNormal(log(2.0), 0.2)
    leaf = uncertain(thin(delay, 0.3); alpha = prior, theta = 1.5)
    tree = compose((cases = leaf,))
    @test parameters(tree) == [:alpha, :theta, :thin]
    @test share(tree) == 0.3
    # Some of the parameters, with a new prior on one.
    partly = update(
        tree, (cases = (alpha = 3.0, theta = LogNormal(0.0, 1.0)),)
    )
    @test free_leaf(event(partly, :cases)) == Gamma(3.0, 1.5)
    @test share(partly) == 0.3
    # All of them.
    fixed = update(tree, (cases = (alpha = 2.0, theta = 1.0, thin = 0.7),))
    @test event(fixed, :cases) == thin(delay, 0.7)
    # A draw takes a new delay under the same layers.
    whole = uncertain(thin(shifted(delay), 1.0); alpha = prior)
    draw = rand(Xoshiro(1), compose((cases = whole,)))
    @test all(isfinite, values(draw))
end

@testitem "a tree uses the moments of its modified leaves" setup = [
    ModifiedTrees,
] begin
    using QuadGK, Random

    last_step = Gamma(3.0, 1.0)
    # Half the hazard of an Exponential doubles its mean.
    slower = modify(Exponential(2.0), -log(2.0))
    tilted = tilt(LogNormal(1.0, 0.5), -0.1)
    sometimes = thin(last_step, t -> exp(-t))
    for (step, m, v) in (
            (shifted(delay), 5.0, 8.0), (weight(delay, 0.5), 2.0, 2.0),
            (thin(delay, 0.3), 2.0, 2.0), (slower, 4.0, 16.0),
            (weight(slower, 2.0), 4.0, 16.0),
            (tilted, mean(tilted), var(tilted)),
            (sometimes, mean(sometimes), var(sometimes)),
        )
        tree = Sequential(step, last_step)
        @test mean(tree) ≈ m + 3
        @test var(tree) ≈ v + 3
    end

    leaf = shifted(delay)
    both = parallel(:admit => leaf, :notif => last_step)
    @test (mean(both).admit, var(both).admit) == (5.0, 8.0)
    split = resolve(:recover => (leaf, 0.6), :die => (last_step, 0.4))
    @test mean(split) ≈ 0.6 * 5 + 0.4 * 3
    race = compete(:recover => leaf, :die => last_step)
    @test mean(race) ≈ quadgk(
        t -> ccdf(leaf, t) * ccdf(last_step, t), 0, 1, Inf
    )[1] rtol = 1.0e-3
    pick = choose(:a => leaf, :b => last_step)
    @test_throws "needs a selection" mean(pick)
    @test mean(event(pick, :a)) == 5
    for tree in (both, race, pick)
        @test parameters(tree) ==
            [:alpha, :theta, :scale, :shift, :alpha, :theta]
    end
    @test parameters(split) == [
        :alpha, :theta, :scale, :shift, :alpha, :theta, :recover, :die,
    ]

    # Draws of the tree have the same moments.
    rng, tree = Xoshiro(1), Sequential(leaf, last_step)
    totals = [sum(values(rand(rng, tree))) for _ in 1:100_000]
    @test mean(totals) ≈ 8 rtol = 0.02
    @test var(totals) ≈ 11 rtol = 0.03
end

@testitem "the observed total of a chain keeps its modified steps" setup = [
    ModifiedTrees,
] begin
    using ComposedDistributions: branch_logdensity
    using ConvolvedDistributions: convolved

    for step in (shifted(delay), thin(delay, 0.3))
        total = observed_distribution(Sequential(step, other))
        expected = convolved(step, other)
        for x in (1.5, 4.0, 8.0)
            @test cdf(total, x) ≈ cdf(expected, x)
            @test pdf(total, x) ≈ pdf(expected, x)
        end
    end
    # The total would drop the weight of one step.
    @test_throws "put the weight outside" observed_distribution(
        Sequential(weight(delay, 0.5), other)
    )
    # A chance of being seen is part of the density of a branch and of a chain.
    seen = thin(delay, chance)
    @test branch_logdensity(seen, 2.0) ≈ log(chance(2.0)) + logpdf(delay, 2.0)
    @test logpdf(Sequential(seen, other), [1.5, 2.0]) ≈
        logpdf(seen, 1.5) + logpdf(other, 2.0)
end

@testitem "a delay that varies is resolved under a modifier" setup = [
    ModifiedTrees,
] begin
    at(t) = LogNormal(1.0 + 0.1t, 0.5)
    varies = varying(at; covariate = :time, reference = at(0.0))
    for (name, (change, _)) in modifiers
        @testset "$name" begin
            @test has_varying(change(varies))
            @test !has_varying(change(at(0.0)))
            @test same(instantiate(change(varies); time = 3.0), change(at(3.0)))
        end
    end
    # The modifier can vary too.
    leaf = varying(
        t -> shifted(at(t)); covariate = :time, reference = shifted(at(0.0))
    )
    tree = sequential(:step => leaf, :tail => delay)
    @test has_varying(tree)
    resolved = instantiate(tree; time = 5.0)
    @test !has_varying(resolved)
    @test event(resolved, :step) == shifted(at(5.0))
    @test mean(resolved) ≈ mean(shifted(at(5.0))) + 2
end

@testitem "effective_intensity multiplies the thin by the chance of a branch" setup = [
    ModifiedTrees,
] begin
    using Distributions: probs

    leaf = thin(delay, 0.3)
    split = resolve(:death => (leaf, 0.4), :disch => other)
    never = resolve(:event => (leaf, 0.4), :none => (no_event(), 0.6))
    race = compete(:death => leaf, :recover => other)
    for (tree, path, expected) in (
            (sequential(:a => other, :b => leaf), (:b,), 0.3),
            (parallel(:a => leaf, :b => other), (:a,), 0.3),
            (choose(:a => leaf, :b => other), (:a,), 0.3),
            (split, (:death,), 0.3 * 0.4), (never, (:event,), 0.3 * 0.4),
            (race, (:death,), 0.3 * probs(race).death),
            (sequential(:a => other, :b => split), (:b, :death), 0.3 * 0.4),
        )
        @test effective_intensity(tree, path) ≈ expected
    end
    for (tree, path, message) in (
            (split, (:disch,), "no declared intensity"),
            (never, (:none,), "no declared intensity"),
            (split, (:nope,), "no child named"),
        )
        @test_throws message effective_intensity(tree, path)
    end
end
