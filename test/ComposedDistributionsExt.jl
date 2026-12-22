@testitem "Composed extension: modifiers collapse a Sequential chain" begin
    using Distributions
    using ComposedDistributions

    # The extension loads once ComposedDistributions is present.
    @test Base.get_extension(
        ModifiedDistributions,
        :ModifiedDistributionsComposedDistributionsExt
    ) !== nothing

    # A composed chain observes one scalar (the convolved total of its steps);
    # a modifier applied to the chain modifies that observed quantity. (A flat
    # NamedTuple lowers to Parallel, so build the chain with `sequential`.)
    seq = sequential(
        :onset_admit => Gamma(2.0, 1.0),
        :admit_death => LogNormal(0.5, 0.4)
    )
    obs = observed_distribution(seq)
    x = 3.0

    # weight: the observed total carries the likelihood weight.
    wd = weight(seq, 5.0)
    @test wd isa ModifiedDistributions.Weighted
    @test logpdf(wd, x) ≈ 5.0 * logpdf(obs, x)
    @test pdf(wd, x) ≈ pdf(obs, x)
    @test get_dist(wd) isa typeof(obs)

    # Missing-weight constructor: weight supplied at observation time.
    wm = weight(seq)
    @test ismissing(wm.weight)
    @test logpdf(wm, (value = x, weight = 2.0)) ≈ 2.0 * logpdf(obs, x)

    # Per-observation weights build a Product over the observed total.
    wv = weight(seq, [2.0, 3.0])
    @test wv isa Product
    # The shared observed total now routes through Convolved's batched
    # quadrature (one grid for the batch), so allow the ~1e-4 relative
    # difference from per-point solves.
    @test logpdf(wv, [x, x + 0.5]) ≈
        2.0 * logpdf(obs, x) + 3.0 * logpdf(obs, x + 0.5) rtol = 1.0e-3

    # thin: the observed total is the wrapped distribution.
    th = thin(seq, 0.5)
    @test get_dist(th) isa typeof(obs)
    @test logpdf(th, x) ≈ log(0.5) + logpdf(obs, x)

    # nothing threads through unchanged, mirroring the univariate forms.
end

@testitem "Composed extension: forward transforms and affine on a chain" begin
    using Distributions
    using ComposedDistributions

    seq = sequential(
        :onset_admit => Gamma(2.0, 1.0),
        :admit_death => LogNormal(0.5, 0.4)
    )
    obs = observed_distribution(seq)
    x = 3.0

    # thin makes the observed total defective (mass 0.3, the log-density gains
    # log 0.3); cumulative / series_transform stay transparent to logpdf. All
    # carry their ops for a downstream series.
    th = thin(seq, 0.3)
    @test th isa ModifiedDistributions.Transformed
    @test th.op isa ModifiedDistributions.ThinOp
    @test logpdf(th, x) ≈ log(0.3) + logpdf(obs, x)
    @test occurrence_probability(th) ≈ 0.3
    @test_throws ArgumentError thin(seq, 1.5)

    cu = cumulative(seq)
    @test cu.op isa ModifiedDistributions.CumulativeOp
    @test logpdf(cu, x) ≈ logpdf(obs, x)

    tr = series_transform(seq, s -> 2.0 .* s)
    @test tr isa ModifiedDistributions.Transformed
    @test logpdf(tr, x) ≈ logpdf(obs, x)

    # affine: change of variables on the observed total.
    ad = affine(seq; scale = 2.0, shift = 1.0)
    @test ad isa ModifiedDistributions.Affine
    @test logpdf(ad, 2.0 * x + 1.0) ≈ logpdf(obs, x) - log(2.0)
    @test mean(ad) ≈ 2.0 * mean(obs) + 1.0
end

@testitem "Composed extension: univariate composers need no methods" begin
    using Distributions
    using ComposedDistributions

    # A one_of node is already univariate, so the modifier constructors accept
    # it directly (no extension methods involved) and modify it in place.
    r = resolve(:death => (Gamma(1.5, 1.0), 0.3), :disch => Gamma(2.0, 1.5))
    x = 2.0

    wd = weight(r, 4.0)
    @test wd isa ModifiedDistributions.Weighted
    @test get_dist(wd) === r
    @test logpdf(wd, x) ≈ 4.0 * logpdf(r, x)

    th = thin(r, 0.5)
    @test get_dist(th) === r
    @test logpdf(th, x) ≈ log(0.5) + logpdf(r, x)
end

@testitem "Composed extension: modify collapses a Sequential chain" begin
    using Distributions
    using ComposedDistributions

    seq = sequential(
        :onset_admit => Gamma(2.0, 1.0),
        :admit_death => LogNormal(0.5, 0.4)
    )
    obs = observed_distribution(seq)
    x = 3.0

    # modify: the observed total carries the hazard modification.
    md = modify(seq, -log(2.0))
    @test md isa ModifiedDistributions.Modified
    @test logpdf(md, x) ≈ logpdf(modify(obs, -log(2.0)), x)
    @test ccdf(md, x) ≈ ccdf(modify(obs, -log(2.0)), x)

    # The link keyword threads through to the collapsed form.
    mi = modify(seq, 0.2; link = identity)
    @test mi isa ModifiedDistributions.Modified
    @test logpdf(mi, x) ≈ logpdf(modify(obs, 0.2; link = identity), x)

    # nothing threads through unchanged, mirroring weight/thin.
end

@testitem "Composed extension: modifiers map over Parallel endpoints" begin
    using ComposedDistributions: event
    using Distributions
    using ComposedDistributions
    using ComposedDistributions: Parallel
    using ComposedDistributions: component_names

    # A Parallel has several INDEPENDENT endpoints and no single observed
    # scalar, so a modifier applies to ALL of its branches: the same modifier
    # wraps each endpoint and the result is a Parallel of modified branches
    # with the branch names preserved.
    g = Gamma(2.0, 1.0)
    ln = LogNormal(0.5, 0.4)
    par = parallel(:admit => g, :notif => ln)
    x = [3.0, 2.5]

    # weight: every branch endpoint carries the likelihood weight, and the
    # Parallel logpdf sums the per-branch weighted densities.
    wd = weight(par, 5.0)
    @test wd isa Parallel
    @test component_names(wd) == (:admit, :notif)
    @test event(wd, :admit) isa ModifiedDistributions.Weighted
    @test event(wd, :notif) isa ModifiedDistributions.Weighted
    @test get_dist(event(wd, :admit)) === g
    @test logpdf(wd, x) ≈ 5.0 * logpdf(g, x[1]) + 5.0 * logpdf(ln, x[2])

    # affine: change of variables on each branch endpoint.
    ad = affine(par; scale = 2.0, shift = 1.0)
    @test ad isa Parallel
    @test component_names(ad) == (:admit, :notif)
    @test event(ad, :admit) isa ModifiedDistributions.Affine
    @test event(ad, :notif) isa ModifiedDistributions.Affine
    @test mean(event(ad, :admit)) ≈ 2.0 * mean(g) + 1.0
    @test mean(event(ad, :notif)) ≈ 2.0 * mean(ln) + 1.0

    # thin / cumulative / series_transform: forward-series ops on each branch.
    th = thin(par, 0.3)
    @test th isa Parallel
    @test event(th, :admit) isa ModifiedDistributions.Transformed
    @test event(th, :admit).op isa ModifiedDistributions.ThinOp

    cu = cumulative(par)
    @test event(cu, :notif).op isa ModifiedDistributions.CumulativeOp

    tr = series_transform(par, s -> 2.0 .* s)
    @test event(tr, :admit) isa ModifiedDistributions.Transformed

    # modify: a hazard modification on each branch endpoint.
    md = modify(par, -log(2.0))
    @test md isa Parallel
    @test event(md, :admit) isa ModifiedDistributions.Modified
    @test logpdf(event(md, :admit), x[1]) ≈ logpdf(modify(g, -log(2.0)), x[1])

    # nothing threads through unchanged, mirroring the univariate/Sequential
    # forms (this replaces the previous unsupported/erroring behaviour).
end

@testitem "Composed extension: Parallel modifiers nest and take vector weights" begin
    using ComposedDistributions: event
    using Distributions
    using ComposedDistributions
    using ComposedDistributions: Parallel
    using ComposedDistributions: component_names

    # A branch may itself be a nested Sequential (collapsed to its observed
    # total by the Sequential methods) or a leaf; the same modifier maps over
    # both, so a Parallel of mixed branches modifies each independently.
    seq = sequential(
        :onset_admit => Gamma(2.0, 1.0),
        :admit_death => LogNormal(0.5, 0.4)
    )
    leaf = Gamma(3.0, 1.0)
    par = parallel(:chain => seq, :direct => leaf)

    ad = affine(par; scale = 2.0)
    @test ad isa Parallel
    @test component_names(ad) == (:chain, :direct)
    # The nested Sequential branch collapses to its observed total under the
    # affine; the leaf branch is wrapped directly.
    @test event(ad, :chain) isa ModifiedDistributions.Affine
    @test get_dist(event(ad, :chain)) isa typeof(observed_distribution(seq))
    @test event(ad, :direct) isa ModifiedDistributions.Affine
    @test get_dist(event(ad, :direct)) === leaf

    wd = weight(par, 4.0)
    @test wd isa Parallel
    @test component_names(wd) == (:chain, :direct)
    # The nested Sequential branch collapses to its observed total under the
    # weight; the leaf branch weights directly.
    @test event(wd, :chain) isa ModifiedDistributions.Weighted
    @test get_dist(event(wd, :chain)) isa typeof(observed_distribution(seq))
    @test event(wd, :direct) isa ModifiedDistributions.Weighted
    @test get_dist(event(wd, :direct)) === leaf

    # Per-observation weights are not defined for a Parallel: each branch is an
    # independent endpoint, and a vector weight builds a multivariate Product
    # per branch (not a valid Parallel branch), so the form errors
    # informatively.
    par2 = parallel(:admit => Gamma(2.0, 1.0), :notif => LogNormal(0.5, 0.4))
    @test_throws ArgumentError weight(par2, [2.0, 3.0])
end

@testitem "Composed extension: batched scoring through a modified chain" begin
    using Distributions
    using ComposedDistributions

    seq = sequential(
        :onset_admit => Gamma(2.0, 1.0),
        :admit_death => LogNormal(0.5, 0.4)
    )
    xs = [2.0, 3.0, 4.5]

    # A vector observation on a modified chain scores per point, delegating
    # the whole batch to the collapsed observed distribution in one call, and
    # matches the scalar map within quadrature tolerance (the batched
    # single-solve grid differs slightly from per-point solves in the tail).
    ad = affine(seq; scale = 2.0, shift = 1.0)
    batched = logpdf(ad, xs)
    @test batched isa AbstractVector
    @test length(batched) == 3
    @test isapprox(batched, map(x -> logpdf(ad, x), xs); rtol = 1.0e-3)
end

# --- Direction 2: a modified leaf inside a composed tree --------------------
#
# A modified leaf (`Affine` / `Weighted` / `Transformed` / `Modified`) peels
# correctly inside a composed tree (`free_leaf` reaches the inner delay,
# `rewrap_leaf` rebuilds the modifier, `shared_tag` sees through it), and a
# `thin(...)` reporting probability surfaces as a free `:thin` parameter
# through the core's `extra_leaf_params` / `set_extra_leaf_params` hooks.

# The free-parameter rows of `composed_to_table`, as columns (the
# `role == :param` projection of the full node/attribute/param table).
@testsnippet ComposedParamRows begin
    using ComposedDistributions: composed_to_table

    function param_rows(d)
        tbl = composed_to_table(d)
        keep = findall(==(:param), tbl.role)
        return (;
            edge = tbl.edge[keep], param = tbl.param[keep],
            value = tbl.value[keep], support = tbl.support[keep],
            prior = tbl.prior[keep],
        )
    end
end

@testitem "Modified extension: free_leaf / rewrap_leaf / shared_tag" begin
    using Distributions
    using ComposedDistributions
    using ModifiedDistributions: affine, weight, thin, modify, get_dist

    # The extension loads once ComposedDistributions is present.
    @test Base.get_extension(
        ModifiedDistributions,
        :ModifiedDistributionsComposedDistributionsExt
    ) !== nothing

    inner = Gamma(2.0, 1.0)
    aff = affine(inner; scale = 2.0, shift = 1.0)
    wt = weight(inner, 0.5)
    th = thin(inner, 0.3)
    mod = modify(inner, 0.5)

    # get_dist peels exactly one modifier layer.
    @test get_dist(aff) === inner
    @test get_dist(wt) === inner
    @test get_dist(th) === inner
    @test get_dist(mod) === inner

    # free_leaf reaches the inner free delay through each modifier.
    @test ComposedDistributions.free_leaf(aff) == inner
    @test ComposedDistributions.free_leaf(wt) == inner
    @test ComposedDistributions.free_leaf(th) == inner
    @test ComposedDistributions.free_leaf(mod) == inner

    # rewrap_leaf rebuilds the modifier around a new inner delay.
    new_inner = Gamma(3.0, 1.5)
    raff = ComposedDistributions.rewrap_leaf(aff, new_inner)
    @test ComposedDistributions.free_leaf(raff) == new_inner
    @test get_dist(raff) == new_inner
    rwt = ComposedDistributions.rewrap_leaf(wt, new_inner)
    @test rwt isa ModifiedDistributions.Weighted
    @test ComposedDistributions.free_leaf(rwt) == new_inner
    @test rwt.weight == wt.weight
    rmod = ComposedDistributions.rewrap_leaf(mod, new_inner)
    @test rmod isa ModifiedDistributions.Modified
    @test ComposedDistributions.free_leaf(rmod) == new_inner
    @test rmod.effect == mod.effect
    @test rmod.link == mod.link

    # A shared tag is visible through a modifier wrapper. (`Shared`'s declared
    # value-support is generic `ValueSupport`, so it cannot itself be wrapped
    # in a `Modified` — that constructor requires a `Continuous`-typed inner
    # distribution — but `shared_tag`/`free_leaf` peel through `Modified`
    # just as they do the other modifiers, tested above via `mod`.)
    tagged = ComposedDistributions.shared(:inc, inner)
    @test ComposedDistributions.shared_tag(tagged) == :inc
    @test ComposedDistributions.shared_tag(affine(tagged; scale = 2.0)) == :inc
    @test ComposedDistributions.shared_tag(thin(tagged, 0.3)) == :inc
    @test ComposedDistributions.shared_tag(weight(tagged, 0.5)) == :inc
end

@testitem "Modified extension: composed_to_table peels a modified \
leaf" setup = [
    ComposedParamRows,
] begin
    using Distributions
    using ComposedDistributions
    using ModifiedDistributions: affine, weight, modify

    # A composed tree with an affine-modified leaf reports only the inner free
    # delay's parameters (the affine scale/shift are fixed structure).
    tree = compose(
        (
            onset_admit = affine(Gamma(2.0, 1.0); scale = 2.0),
            admit_death = LogNormal(0.5, 0.4),
        )
    )
    tbl = param_rows(tree)
    @test tbl.param == [:alpha, :theta, :scale, :shift, :mu, :sigma]

    # Likewise a hazard-modified leaf lists its effect.
    mtree = compose(
        (
            onset_admit = modify(Gamma(2.0, 1.0), 0.5),
            admit_death = LogNormal(0.5, 0.4),
        )
    )
    mtbl = param_rows(mtree)
    @test mtbl.param == [:alpha, :theta, :effect, :mu, :sigma]

    # A weighted leaf adds no row: the likelihood weight is data.
    wtree = compose(
        (
            onset_admit = weight(Gamma(2.0, 1.0), 5.0),
            admit_death = LogNormal(0.5, 0.4),
        )
    )
    wtbl = param_rows(wtree)
    @test wtbl.param == [:alpha, :theta, :mu, :sigma]
end

@testitem "Modified extension: modifier layers round-trip through the \
table" begin
    using Distributions
    using ComposedDistributions
    using ComposedDistributions: node_attributes, from_table
    using ModifiedDistributions
    using ModifiedDistributions: affine, weight, modify, cumulative, thin

    aff = affine(Gamma(2.0, 1.0); scale = 2.0, shift = 1.0)
    wt = weight(Gamma(2.0, 1.0), 5.0)
    wm = weight(Gamma(2.0, 1.0))
    mod = modify(Gamma(2.0, 1.0), 0.5)
    cu = cumulative(Gamma(2.0, 1.0))

    # Each modifier's fixed structure is its own `:attribute` rows.
    @test node_attributes(aff) == (; scale = 2.0, shift = 1.0)
    @test node_attributes(wt) == (; weight = 5.0)
    @test ismissing(node_attributes(wm).weight)
    @test node_attributes(mod) == (; effect = 0.5, link = mod.link)
    @test node_attributes(cu) == (; op = cu.op)

    # `from_table` re-applies each layer from exactly those attributes.
    g = Gamma(3.0, 1.5)
    @test from_table(ModifiedDistributions.Affine, g, node_attributes(aff)) ==
        affine(g; scale = 2.0, shift = 1.0)
    @test from_table(ModifiedDistributions.Weighted, g, node_attributes(wt)) ==
        weight(g, 5.0)
    rwm = from_table(ModifiedDistributions.Weighted, g, node_attributes(wm))
    @test rwm isa ModifiedDistributions.Weighted
    @test get_dist(rwm) == g
    @test ismissing(ModifiedDistributions.get_weight(rwm))
    @test from_table(ModifiedDistributions.Modified, g, node_attributes(mod)) ==
        modify(g, 0.5)
    @test from_table(
        ModifiedDistributions.Transformed, g, node_attributes(cu)
    ) == cumulative(g)

    # Each modifier is one `:node` layer row above its inner leaf, and the
    # whole tree rebuilds from its own table.
    tree = compose((a = aff, b = mod, c = cu, d = LogNormal(0.5, 0.4), e = wt))
    tbl = composed_to_table(tree)
    layer_nodes(edge) = [
        tbl.node[i] for i in eachindex(tbl.edge)
            if tbl.edge[i] === edge && tbl.role[i] === :node
    ]
    @test layer_nodes(:a) == [ModifiedDistributions.Affine, Gamma]
    @test layer_nodes(:b) == [ModifiedDistributions.Modified, Gamma]
    @test layer_nodes(:c) == [ModifiedDistributions.Transformed, Gamma]
    @test layer_nodes(:e) == [ModifiedDistributions.Weighted, Gamma]
    @test compose(tbl) == tree

    # A thinned leaf's `:thin` row is a `:param` row at the leaf's edge. The
    # table reader peels it off before building the inner leaf and applies it
    # through `set_extra_leaf_params`, so a thinned leaf (and an affine over
    # one) rebuilds from its table.
    ttree = compose((cases = thin(LogNormal(1.5, 0.4), 0.3),))
    @test compose(composed_to_table(ttree)) == ttree
    atree = compose(
        (cases = affine(thin(LogNormal(1.5, 0.4), 0.3); scale = 2.0),)
    )
    @test compose(composed_to_table(atree)) == atree
    wttree = compose((cases = weight(thin(LogNormal(1.5, 0.4), 0.3), 2.0),))
    @test compose(composed_to_table(wttree)) == wttree

    # Nested thin layers keep every factor: the outermost is `:thin_1`, then
    # `:thin_2`, and so on (`ModifiedDistributions.thin_layer_key`), and they
    # round-trip in order.
    @test ModifiedDistributions.thin_layer_key(1, 1) === :thin
    @test ModifiedDistributions.thin_layer_key(2, 3) === :thin_2
    nested = thin(thin(Gamma(2.0, 1.0), 0.4), 0.7)
    extras = ComposedDistributions.extra_leaf_params(nested)
    @test keys(extras) == (:thin_1, :thin_2)
    @test extras.thin_1.value == 0.7
    @test extras.thin_2.value == 0.4
    ntree = compose((cases = nested,))
    @test compose(composed_to_table(ntree)) == ntree
    triple = thin(thin(thin(Gamma(2.0, 1.0), 0.2), 0.4), 0.7)
    @test keys(ComposedDistributions.extra_leaf_params(triple)) ==
        (:thin_1, :thin_2, :thin_3)
    ttree3 = compose((cases = affine(triple; scale = 2.0),))
    @test compose(composed_to_table(ttree3)) == ttree3
    rebuilt = ComposedDistributions.set_extra_leaf_params(
        nested, (thin_1 = 0.5, thin_2 = 0.1)
    )
    @test rebuilt == thin(thin(Gamma(2.0, 1.0), 0.1), 0.5)

    # Nested weights multiply into one layer or round-trip as written.
    wtree = compose((cases = weight(weight(Gamma(2.0, 1.0), 2.0), 3.0),))
    @test compose(composed_to_table(wtree)) == wtree
end

@testitem "Modified extension: registered with CD's generated codec" begin
    using Distributions
    using ComposedDistributions: unflatten, flatten, flat_dimension,
        reconstruct, uncertain, update, event, compose, free_leaf
    using ModifiedDistributions: affine, weight, thin, modify

    # ComposedDistributions 0.2 resolves leaf names at runtime from the
    # instance-level hooks; confirm every modifier family peels correctly
    # through the GENERATED codec
    # (`flat_dimension`/`unflatten`/`flatten`/`reconstruct`), not just the
    # runtime `composed_to_table` walk the tests above exercise.

    # Affine: fixed structure (scale/shift) peels away, leaving the inner
    # Gamma's own two parameters estimated.
    aff_tree = compose(
        (
            onset = uncertain(
                affine(
                    Gamma(2.0, 1.0); scale = 2.0,
                    shift = 1.0
                );
                alpha = LogNormal(log(2.0), 0.2), theta = LogNormal(0.0, 0.2)
            ),
        )
    )
    @test flat_dimension(aff_tree) == 2
    nt = unflatten(aff_tree, [3.0, 1.5])
    @test nt.onset.alpha == 3.0 && nt.onset.theta == 1.5
    @test flatten(aff_tree, nt) == [3.0, 1.5]
    rebuilt = reconstruct(aff_tree, [3.0, 1.5])
    @test rebuilt == update(aff_tree, nt)
    @test free_leaf(event(rebuilt, :onset)) == Gamma(3.0, 1.5)

    # Weighted: the weight is fixed structure, same shape as Affine.
    wt_tree = compose(
        (
            onset = uncertain(
                weight(Gamma(2.0, 1.0), 5.0);
                alpha = LogNormal(log(2.0), 0.2)
            ),
        )
    )
    @test flat_dimension(wt_tree) == 1
    wt_rebuilt = reconstruct(wt_tree, [3.0])
    @test free_leaf(event(wt_rebuilt, :onset)) == Gamma(3.0, 1.0)
    @test event(wt_rebuilt, :onset).weight == 5.0

    # Modified: the effect/link are fixed structure, same shape again.
    md_tree = compose(
        (
            onset = uncertain(
                modify(Gamma(2.0, 1.0), 0.5);
                alpha = LogNormal(log(2.0), 0.2)
            ),
        )
    )
    @test flat_dimension(md_tree) == 1
    md_rebuilt = reconstruct(md_tree, [3.0])
    @test free_leaf(event(md_rebuilt, :onset)) == Gamma(3.0, 1.0)

    # Transformed carrying a ThinOp: the ONE case that owns an extra
    # parameter of its own -- two estimated parameters (alpha, thin), not one.
    th_tree = compose(
        (
            onset = uncertain(
                thin(Gamma(2.0, 1.0), 0.3);
                alpha = LogNormal(log(2.0), 0.2), thin = Beta(2.0, 2.0)
            ),
        )
    )
    @test flat_dimension(th_tree) == 2
    th_nt = unflatten(th_tree, [3.0, 0.6])
    @test th_nt.onset.alpha == 3.0 && th_nt.onset.thin == 0.6
    @test flatten(th_tree, th_nt) == [3.0, 0.6]
    th_rebuilt = reconstruct(th_tree, [3.0, 0.6])
    th_leaf = event(th_rebuilt, :onset)
    @test free_leaf(th_leaf) == Gamma(3.0, 1.0)
    @test th_leaf.op.factor == 0.6

    # Transformed carrying a CumulativeOp (not a ThinOp): no extra, peels
    # through exactly like Affine/Weighted/Modified -- the general
    # Transformed registration, not the ThinOp-specific one, applies.
    cu_tree = compose(
        (
            onset = uncertain(
                ModifiedDistributions.cumulative(
                    Gamma(2.0, 1.0)
                );
                alpha = LogNormal(log(2.0), 0.2)
            ),
        )
    )
    @test flat_dimension(cu_tree) == 1

    # Nested: thin(affine(Gamma(...))) -- the affine layer's scale/shift stay
    # hidden, the thin factor is the one extra, and the native rows come from
    # the innermost Gamma, exercising BOTH registered entries in one peel.
    nested_tree = compose(
        (
            onset = uncertain(
                thin(affine(Gamma(2.0, 1.0); scale = 2.0, shift = 1.0), 0.3);
                alpha = LogNormal(log(2.0), 0.2), thin = Beta(2.0, 2.0)
            ),
        )
    )
    @test flat_dimension(nested_tree) == 2
    nested_rebuilt = reconstruct(nested_tree, [3.0, 0.6])
    nested_leaf = event(nested_rebuilt, :onset)
    @test free_leaf(nested_leaf) == Gamma(3.0, 1.0)
    @test nested_leaf.op.factor == 0.6
end

@testitem "Modified extension: thin factor surfaces through \
composed_to_table" setup = [
    ComposedParamRows,
] begin
    using ComposedDistributions: event
    using Distributions
    using ComposedDistributions
    using ModifiedDistributions: thin
    import ComposedDistributions: extra_leaf_params

    # thin(leaf, p) is a Transformed carrying a ThinOp; the core's extra-param
    # hooks now surface its reporting probability as a free `:thin` row,
    # mirroring CensoredDistributions' forward_transform.jl precedent.
    tree = compose(
        (inc = Gamma(2.0, 1.0), cases = thin(LogNormal(1.5, 0.4), 0.3))
    )
    tbl = param_rows(tree)
    @test tbl.param == [:alpha, :theta, :mu, :sigma, :thin]

    thin_row = only(filter(i -> tbl.param[i] == :thin, eachindex(tbl.param)))
    @test tbl.edge[thin_row] === :cases
    @test tbl.value[thin_row] == 0.3
    @test tbl.support[thin_row] == (0.0, 1.0)

    leaf = event(tree, :cases)
    @test extra_leaf_params(leaf) ==
        (thin = (value = 0.3, support = (0.0, 1.0)),)
end

@testitem "Modified extension: thin factor round-trips through update" setup = [
    ComposedParamRows,
] begin
    using ComposedDistributions: event
    using Distributions
    using ComposedDistributions
    # `update` is `public`, not exported, so reach it explicitly.
    using ComposedDistributions: update
    using ModifiedDistributions
    using ModifiedDistributions: thin, affine, get_dist
    import ComposedDistributions: set_extra_leaf_params

    tree = compose((cases = thin(LogNormal(1.5, 0.4), 0.3),))

    # update re-routes a new thin weight into the ThinOp, keeping the inner
    # delay params, and the new weight surfaces back through composed_to_table.
    updated = update(tree, (cases = (mu = 1.0, sigma = 0.5, thin = 0.6),))
    leaf = event(updated, :cases)
    @test leaf isa ModifiedDistributions.Transformed
    @test leaf.op isa ModifiedDistributions.ThinOp
    @test leaf.op.factor == 0.6
    @test get_dist(leaf) == LogNormal(1.0, 0.5)

    rt = param_rows(updated)
    @test rt.value[findfirst(==(:thin), rt.param)] == 0.6

    # A thinned leaf wrapped in an affine layer: the setter reaches the ThinOp
    # and the layer's own scale and shift, every one supplied.
    wrapped = affine(thin(Gamma(2.0, 1.0), 0.4); scale = 2.0)
    reset = set_extra_leaf_params(
        wrapped, (thin = 0.9, scale = 3.0, shift = 0.5)
    )
    @test reset isa ModifiedDistributions.Affine
    @test reset.dist.op.factor == 0.9
    @test ModifiedDistributions.get_scale(reset) == 3.0
    @test ModifiedDistributions.get_shift(reset) == 0.5

    # Likewise through a likelihood weight, which keeps its weight.
    wwrapped = weight(thin(Gamma(2.0, 1.0), 0.4), 2.0)
    wreset = set_extra_leaf_params(wwrapped, (thin = 0.9,))
    @test wreset isa ModifiedDistributions.Weighted
    @test wreset.weight == 2.0
    @test wreset.dist.op.factor == 0.9
    @test set_extra_leaf_params(weight(Gamma(2.0, 1.0), 2.0), (;)) ==
        weight(Gamma(2.0, 1.0), 2.0)
end

@testitem "Modified extension: uncertain specs seen through a modifier" begin
    using ComposedDistributions: event
    using Distributions, Random
    using ComposedDistributions
    # `update` is `public`, not exported, so reach it explicitly.
    using ComposedDistributions: update
    using ModifiedDistributions: affine, modify

    u = uncertain(Gamma(2.0, 1.0); alpha = LogNormal(log(2.0), 0.2))
    au = affine(u; scale = 2.0, shift = 0.0)

    # The spec protocol sees through the modifier, so the uncertainty is
    # visible to the routing predicate and the prior column.
    @test ComposedDistributions.uncertain_specs(au) == u.specs
    @test has_uncertain(au)

    # Likewise through a hazard-modified leaf.
    mu = modify(u, 0.5)
    @test ComposedDistributions.uncertain_specs(mu) == u.specs
    @test has_uncertain(mu)

    # The marginal `rand` draws through the modifier (a fresh parameter each
    # call), and `update` collapses the wrapped uncertainty; the strict form
    # supplies the modifier's own parameters too.
    tree = compose((onset_admit = au,))
    @test all(isfinite, values(rand(Xoshiro(1), tree)))
    collapsed = update(
        tree,
        (
            onset_admit = (
                alpha = 3.0, theta = 1.0, scale = 2.0, shift = 0.0,
            ),
        )
    )
    leaf = event(collapsed, :onset_admit)
    @test !has_uncertain(leaf)
    @test ComposedDistributions.free_leaf(leaf) == Gamma(3.0, 1.0)
end

@testitem "Modified extension: CD leaf-protocol completeness" begin
    using Distributions
    using ComposedDistributions
    using ComposedDistributions.TestUtils: test_leaf_protocol_completeness
    using ModifiedDistributions: affine, weight, thin, cumulative

    # CD's own conformance check: an attached prior, a shared tie and the
    # per-leaf moments all stay visible through each modifier layer.
    # (`Modified` cannot wrap a `Shared` leaf, whose declared value support is
    # generic, so it is covered by the uncertain-specs testitem above instead.)
    test_leaf_protocol_completeness(
        d -> affine(d; scale = 2.0, shift = 1.0); name = "affine"
    )
    test_leaf_protocol_completeness(d -> weight(d, 2.0); name = "weight")
    test_leaf_protocol_completeness(d -> thin(d, 0.3); name = "thin")
    test_leaf_protocol_completeness(cumulative; name = "cumulative")
end

@testitem "Modified extension: draws agree with the cdf and the moments" begin
    using Distributions
    using ComposedDistributions.TestUtils: test_sampling_consistency
    using ModifiedDistributions: affine, weight

    base = Gamma(2.0, 1.0)
    test_sampling_consistency(affine(base; scale = 2.0, shift = 1.0))
    test_sampling_consistency(weight(base, 2.0))
end

@testitem "Modified extension: a Modified leaf reports its effect parameters" begin
    using Distributions
    using ComposedDistributions
    using ModifiedDistributions: modify
    import ComposedDistributions: extra_leaf_params, set_extra_leaf_params

    # A scalar effect is one parameter; a function effect has none.
    mod = modify(Gamma(2.0, 1.0), 0.5)
    expected = (effect = (value = 0.5, support = (-Inf, Inf)),)
    @test extra_leaf_params(mod) == expected
    @test extra_leaf_params(modify(Gamma(2.0, 1.0), t -> 0.1 * t)) == (;)

    # Setting no extras is the identity, and setting one replaces it.
    reset = set_extra_leaf_params(mod, (;))
    @test reset isa typeof(mod)
    @test reset.dist == mod.dist
    @test reset.effect == mod.effect
    @test set_extra_leaf_params(mod, (effect = 0.9,)).effect == 0.9
end

@testitem "Modified extension: Affine moments honour scale/shift" begin
    using Distributions, Statistics, Random
    using ComposedDistributions
    using ComposedDistributions: Sequential
    using ModifiedDistributions: affine, weight, thin

    # A chain with an affine step: the overall mean/var must honour the affine
    # scale/shift, matching the samples `rand` draws. The default `leaf_mean`
    # peels the affine off (`mean(free_leaf(leaf))`), understating both
    # moments; the ext's `leaf_mean(::Affine)` / `leaf_var(::Affine)` fix that.
    seq = Sequential(
        affine(Gamma(2.0, 1.0); scale = 2.0, shift = 1.0),
        Gamma(3.0, 1.0)
    )
    # Analytic honoured totals: leaf affine mean = 2*2 + 1 = 5, plus Gamma(3,1)
    # mean 3 → 8; leaf affine var = 2^2 * 2 = 8, plus Gamma(3,1) var 3 → 11.
    @test mean(seq) ≈ 8.0
    @test var(seq) ≈ 11.0

    # Monte-Carlo cross-check the analytic totals against the samples.
    rng = Xoshiro(7)
    tot = [sum(values(rand(rng, seq))) for _ in 1:200_000]
    @test mean(tot) ≈ 8.0 rtol = 0.02
    @test var(tot) ≈ 11.0 rtol = 0.02

    # Weighted / Transformed delegate their moments straight to the inner
    # delay, so their free-leaf moment already agrees — no scale/shift to
    # honour.
    wt = weight(Gamma(2.0, 1.0), 0.5)
    th = thin(Gamma(2.0, 1.0), 0.3)
    @test mean(Sequential(wt, Gamma(3.0, 1.0))) ≈ mean(Gamma(2.0, 1.0)) + 3.0
    @test mean(Sequential(th, Gamma(3.0, 1.0))) ≈ mean(Gamma(2.0, 1.0)) + 3.0
end

@testitem "Modified extension: a modifier leaf inside each composer" setup = [
    ComposedParamRows,
] begin
    using ComposedDistributions: event
    using Distributions, QuadGK, Random
    using ComposedDistributions
    using ModifiedDistributions: affine

    aff = affine(Gamma(2.0, 1.0); scale = 2.0, shift = 1.0)
    aff_mean = 2.0 * mean(Gamma(2.0, 1.0)) + 1.0   # 5.0
    aff_var = 2.0^2 * var(Gamma(2.0, 1.0))         # 8.0

    # Sequential: the affine step's honoured moment adds into the chain total.
    seq = sequential(:onset_admit => aff, :admit_death => Gamma(3.0, 1.0))
    @test mean(seq) ≈ aff_mean + 3.0
    @test var(seq) ≈ aff_var + 3.0
    @test param_rows(seq).param ==
        [:alpha, :theta, :scale, :shift, :alpha, :theta]
    @test all(isfinite, values(rand(Xoshiro(1), seq)))

    # Parallel: the affine branch's honoured moment is its endpoint moment.
    par = parallel(:admit => aff, :notif => Gamma(3.0, 1.0))
    @test mean(par).admit ≈ aff_mean
    @test var(par).admit ≈ aff_var
    @test mean(par).notif ≈ 3.0
    @test param_rows(par).param ==
        [:alpha, :theta, :scale, :shift, :alpha, :theta]

    # Resolve: the affine outcome's honoured moment feeds the mixture moment.
    res = resolve(:recover => (aff, 0.6), :die => (Gamma(3.0, 1.0), 0.4))
    @test mean(res) ≈ 0.6 * aff_mean + 0.4 * 3.0
    # The affine outcome lists its inner Gamma params and its own scale and
    # shift; the branch-probability simplex adds its own two entries.
    @test param_rows(res).param ==
        [:alpha, :theta, :scale, :shift, :alpha, :theta, :recover, :die]

    # Compete: the racing-hazard marginal honours the affine through its own
    # ccdf, so the mean is the integral of the product of the survivals.
    cmp = compete(:recover => aff, :die => Gamma(3.0, 1.0))
    @test mean(cmp) ≈ quadgk(
        t -> ccdf(aff, t) * ccdf(Gamma(3.0, 1.0), t), 0, 1, Inf
    )[1] rtol = 1.0e-3
    @test param_rows(cmp).param ==
        [:alpha, :theta, :scale, :shift, :alpha, :theta]

    # Choose: a whole-tree moment is ill-defined, so take the chosen
    # alternative's moment; it honours the affine.
    chz = choose(:a => aff, :b => Gamma(3.0, 1.0))
    @test_throws ArgumentError mean(chz)
    @test mean(event(chz, :a)) ≈ aff_mean
    @test param_rows(chz).param ==
        [:alpha, :theta, :scale, :shift, :alpha, :theta]
end

@testitem "Modified extension: a pooled spec seen through a modifier" begin
    using ComposedDistributions: pool
    using Distributions
    using ComposedDistributions
    using ComposedDistributions: Pool
    using ModifiedDistributions: modify

    # A pool spec attached to an uncertain inner delay, under a hazard
    # modifier: the spec protocol sees the Pool through the Modified wrapper,
    # so routing and codec treat the modified leaf as partially pooled.
    u = uncertain(Gamma(2.0, 1.0); alpha = pool(:g))
    md = modify(u, -log(2.0); link = log)
    @test ComposedDistributions.uncertain_specs(md) == u.specs
    @test u.specs.alpha isa Pool
    @test has_uncertain(md)
end

@testitem "Modified extension: Modified leaf moment is not analytic" begin
    using Distributions
    using ComposedDistributions
    using ComposedDistributions: Sequential
    using ModifiedDistributions: modify

    md = modify(LogNormal(0.5, 0.4), -log(2.0); link = log)
    seq = Sequential(md, Gamma(3.0, 1.0))

    # A Modified has no analytic mean/var (the modified moment needs numeric
    # cumulative-hazard integration). The ext errors informatively rather than
    # silently returning the UNMODIFIED free-leaf moment (which peeling to
    # `mean(free_leaf(md))` would give).
    @test_throws ArgumentError mean(seq)
    @test_throws ArgumentError var(seq)

    # The structural surface still works: the leaf peels and the tree scores.
    @test ComposedDistributions.free_leaf(seq.components[1]) ==
        LogNormal(0.5, 0.4)
    @test logpdf(seq, [1.5, 2.0]) isa Real
end

@testitem "Modified extension: observed_distribution keeps an affine chain step" begin
    using Distributions
    using ComposedDistributions
    using ComposedDistributions: Sequential
    using ConvolvedDistributions: convolved
    using ModifiedDistributions: affine

    aff = affine(Gamma(2.0, 1.0); scale = 2.0, shift = 1.0)
    chain = Sequential(aff, Gamma(3.0, 1.0))

    # observed_distribution keeps the affine step (it is the observed delay,
    # not a free parameter), matching the hand-built Convolved total.
    od = observed_distribution(chain)
    expected = convolved(aff, Gamma(3.0, 1.0))
    for x in (1.5, 4.0, 8.0)
        @test cdf(od, x) ≈ cdf(expected, x)
        @test pdf(od, x) ≈ pdf(expected, x)
    end
end

@testitem "Modified extension: a Varying leaf mapping to affine \
resolves" setup = [
    ComposedParamRows,
] begin
    using ComposedDistributions: event
    using Distributions
    using ComposedDistributions
    using ModifiedDistributions: affine

    # A time-varying leaf whose map yields an affine-modified delay.
    # instantiate resolves the Varying to a concrete affine leaf, which then
    # peels through the modifier extension exactly like a plain affine leaf —
    # the peel composes through both wrappers.
    v = varying(
        t -> affine(Gamma(2.0, 1.0 + 0.1 * t); scale = 2.0, shift = 1.0);
        covariate = :time,
        reference = affine(Gamma(2.0, 1.0); scale = 2.0, shift = 1.0)
    )
    tree = sequential(:step => v, :tail => Gamma(3.0, 1.0))
    @test has_varying(tree)

    resolved = instantiate(tree; time = 5.0)
    @test !has_varying(resolved)

    # The resolved step is the affine at t = 5, with its inner Gamma params and
    # its own scale and shift.
    @test param_rows(resolved).param ==
        [:alpha, :theta, :scale, :shift, :alpha, :theta]
    @test ComposedDistributions.free_leaf(event(resolved, :step)) ==
        Gamma(2.0, 1.5)
    # The overall chain moment honours the resolved affine (mean 2*3+1 = 7).
    @test mean(resolved) ≈ (2.0 * mean(Gamma(2.0, 1.5)) + 1.0) + 3.0
end

@testitem "Modified extension: a modifier wrapping a Varying leaf resolves" begin
    using Distributions
    using ComposedDistributions
    using ModifiedDistributions
    using ModifiedDistributions: affine, weight, thin, modify

    # The OUTER form: a modifier wraps a Varying leaf directly. Without the
    # instantiate/has_varying descent this silently scores against the
    # reference (the footgun has_varying guards against).
    v = varying(
        t -> LogNormal(1.0 + 0.1 * t, 0.5);
        covariate = :time, reference = LogNormal(1.0, 0.5)
    )
    resolved_inner = instantiate(v; time = 3.0)

    @test has_varying(affine(v; scale = 2.0))
    @test has_varying(weight(v, 0.5))
    @test has_varying(thin(v, 0.3))
    @test has_varying(modify(v, 0.5))
    @test !has_varying(modify(LogNormal(1.0, 0.5), 0.5))

    @test instantiate(affine(v; scale = 2.0); time = 3.0) ==
        affine(resolved_inner; scale = 2.0)
    @test instantiate(weight(v, 0.5); time = 3.0) == weight(resolved_inner, 0.5)
    @test instantiate(thin(v, 0.3); time = 3.0) == thin(resolved_inner, 0.3)

    rm = instantiate(modify(v, 0.5); time = 3.0)
    @test rm isa ModifiedDistributions.Modified
    @test rm.dist == resolved_inner
    @test !has_varying(rm)

    # End to end: a Sequential chain with a modified varying step.
    chain = sequential(:step => modify(v, 0.5), :tail => Gamma(3.0, 1.0))
    @test has_varying(chain)
    @test !has_varying(instantiate(chain; time = 3.0))
end

@testitem "Modified extension: modified leaves propagate to observed_distribution" begin
    using Distributions
    using ComposedDistributions
    using ComposedDistributions: Sequential
    using ConvolvedDistributions: convolved, Convolved
    using ModifiedDistributions: affine, weight, thin

    # A Modified-wrapped chain step must participate
    # in the observed-total collapse, not be silently dropped. Each modifier
    # family (affine / weight / thin) wraps the first step of a Sequential;
    # the chain lowers through observed_distribution identically to the
    # hand-built Convolved of the same wrapped leaf.
    tail = Gamma(3.0, 1.0)

    for mod in (
            affine(Gamma(2.0, 1.0); scale = 2.0, shift = 1.0),
            weight(Gamma(2.0, 1.0), 0.5),
            thin(Gamma(2.0, 1.0), 0.3),
        )
        chain = Sequential(mod, tail)

        # The collapse accepts the wrapped leaf: the modifier rides into the
        # observed Convolved total as the first component.
        od = observed_distribution(chain)
        @test od isa Convolved
        @test od.components[1] == mod

        expected = convolved(mod, tail)
        for x in (1.5, 4.0, 8.0)
            @test cdf(od, x) ≈ cdf(expected, x)
            @test pdf(od, x) ≈ pdf(expected, x)
        end
    end
end

@testitem "Modified extension: extra param survives an unsupplied \
round-trip" setup = [
    ComposedParamRows,
] begin
    using ComposedDistributions: event
    using Distributions, Random
    using ComposedDistributions
    # `update` is `public`, not exported, so reach it explicitly.
    using ComposedDistributions: update
    using ModifiedDistributions: thin, get_dist
    import ComposedDistributions: extra_leaf_params

    # The BoundsError crux: a thinned leaf carries an extra `:thin`
    # parameter appended after its native params, but `params(free_leaf(leaf))`
    # holds only the native values. A round-trip that re-pins or draws a
    # NATIVE parameter without supplying `:thin` must fall its `:thin` slot
    # back to the extra map, not index past the native tuple. Before the fix
    # each of the three fallback sites (`uncertain`, `_uncertain_leaf`,
    # `_merge_leaf`) threw.
    th = thin(Gamma(2.0, 1.0), 0.3)

    # `uncertain` with a spec on one native param and a Real pin on the other:
    # exercises the pinning `ntuple` fallback (the `:thin` slot reads the
    # extra value, not `tvals[3]`).
    u = uncertain(th; alpha = LogNormal(log(2.0), 0.2), theta = 1.5)
    @test extra_leaf_params(u) == (thin = (value = 0.3, support = (0.0, 1.0)),)
    tbl = param_rows(compose((cases = u,)))
    @test tbl.param == [:alpha, :theta, :thin]
    @test tbl.value[findfirst(==(:thin), tbl.param)] == 0.3

    # The marginal `rand` draws the spec'd native param and rebuilds the leaf,
    # keeping `:thin`: exercises `_uncertain_leaf`.
    tree = compose((cases = u,))
    # (A thinned leaf is defective, so its draw can be `missing`; a unit factor
    # keeps the tree draw finite while exercising the same rebuild.)
    u1 = uncertain(
        thin(Gamma(2.0, 1.0), 1.0);
        alpha = LogNormal(log(2.0), 0.2),
        theta = 1.5
    )
    @test all(isfinite, values(rand(Xoshiro(1), compose((cases = u1,)))))

    # `update` in merge mode (a distribution value) re-pins one native param
    # and makes another uncertain while `:thin` is untouched: exercises
    # `_merge_leaf`. The thin factor survives the fallback.
    merged = update(tree, (cases = (alpha = 3.0, theta = LogNormal(0.0, 1.0)),))
    leaf = event(merged, :cases)
    expected = (thin = (value = 0.3, support = (0.0, 1.0)),)
    @test extra_leaf_params(leaf) == expected
    @test ComposedDistributions.free_leaf(leaf) == Gamma(3.0, 1.5)

    # A strict-mode collapse supplying every coordinate (native + `:thin`)
    # also round-trips, updating the thin factor.
    collapsed = update(tree, (cases = (alpha = 2.0, theta = 1.0, thin = 0.7),))
    cleaf = event(collapsed, :cases)
    expected = (thin = (value = 0.7, support = (0.0, 1.0)),)
    @test extra_leaf_params(cleaf) == expected
    @test get_dist(cleaf) == Gamma(2.0, 1.0)
end

@testitem "effective_intensity: Resolve scales by its declared branch \
probability" begin
    using ModifiedDistributions, Distributions
    using ComposedDistributions

    tree = resolve(
        :death => (thin(Gamma(1.5, 1.0), 0.3), 0.4),
        :disch => Gamma(2.0, 1.5)
    )
    @test effective_intensity(tree, (:death,)) ≈ 0.3 * 0.4

    # A path naming a branch with no declared factor errors clearly.
    @test_throws ArgumentError effective_intensity(tree, (:disch,))

    # A no-event branch carries no factor either.
    withnone = resolve(
        :event => (thin(Gamma(1.5, 1.0), 0.3), 0.4),
        :none => (no_event(), 0.6)
    )
    @test effective_intensity(withnone, (:event,)) ≈ 0.3 * 0.4
    @test_throws ArgumentError effective_intensity(withnone, (:none,))
end

@testitem "effective_intensity: Compete scales by the hazard-derived \
winning probability" begin
    using ModifiedDistributions, Distributions
    using ComposedDistributions
    using Distributions: probs

    tree = compete(
        :death => thin(Gamma(2.0, 3.0), 0.5), :recover => Gamma(3.0, 2.0)
    )
    p = probs(tree)
    @test effective_intensity(tree, (:death,)) ≈ 0.5 * p.death

    # The winning-probability discount already accounts for the surviving
    # competing cause; it is strictly below the declared factor alone (the
    # `recover` cause has a real chance of winning first).
    @test effective_intensity(tree, (:death,)) < 0.5
end

@testitem "effective_intensity: Sequential/Parallel/Choose pass through \
with no discount" begin
    using ModifiedDistributions, Distributions
    using ComposedDistributions

    seq = sequential(
        :onset_admit => Gamma(2.0, 1.0),
        :admit_death => thin(LogNormal(0.5, 0.4), 0.2)
    )
    @test effective_intensity(seq, (:admit_death,)) ≈ 0.2

    par = parallel(:a => thin(Gamma(2.0, 1.0), 0.6), :b => Gamma(3.0, 1.0))
    @test effective_intensity(par, (:a,)) ≈ 0.6

    ch = choose(
        :index => thin(Gamma(2.0, 1.0), 0.4), :sourced => Gamma(4.0, 1.5)
    )
    @test effective_intensity(ch, (:index,)) ≈ 0.4
end

@testitem "effective_intensity: nested tree multiplies reach down the \
path" begin
    using ModifiedDistributions, Distributions
    using ComposedDistributions

    # A Resolve nested inside a Sequential step: reach accumulates only at the
    # Resolve level (the Sequential step itself is always reached).
    tree = sequential(
        :onset_admit => Gamma(2.0, 1.0),
        :admit_outcome => resolve(
            :death => (thin(Gamma(1.5, 1.0), 0.3), 0.4),
            :disch => Gamma(2.0, 1.5)
        )
    )
    @test effective_intensity(tree, (:admit_outcome, :death)) ≈ 0.3 * 0.4

    # A misnamed path step errors through the same `event` lookup `update`/
    # `prune`/`splice` use.
    @test_throws ArgumentError effective_intensity(
        tree, (:admit_outcome, :nope)
    )
end

@testitem "Modified extension: a time-thinned leaf inside a composed tree" begin
    using ComposedDistributions: event
    using Distributions
    using ComposedDistributions
    using ComposedDistributions: Sequential
    using ComposedDistributions: node_attributes, from_table, branch_logdensity
    using ModifiedDistributions
    using ModifiedDistributions: thin, affine, TimeThinned, get_dist, get_prob
    using QuadGK
    using ComposedDistributions: component_names

    p(t) = 0.9 * exp(-0.1 * t)
    inner = LogNormal(1.0, 0.5)
    td = thin(inner, p)
    @test td isa TimeThinned

    # One peel reaches the free delay, and a rewrap rebuilds around a new one.
    @test get_dist(td) === inner
    @test ComposedDistributions.free_leaf(td) == inner
    new_inner = LogNormal(1.5, 0.4)
    rw = ComposedDistributions.rewrap_leaf(td, new_inner)
    @test rw isa TimeThinned
    @test get_dist(rw) == new_inner
    @test get_prob(rw) === p
    @test ComposedDistributions.extra_leaf_params(td) == (;)
    @test ComposedDistributions.set_extra_leaf_params(td, (;)) === td

    # The detection probability is fixed structure, carried through the table.
    @test node_attributes(td) == (; prob = p)
    @test from_table(TimeThinned, new_inner, node_attributes(td)) == rw
    tree = compose((cases = td, delay = Gamma(2.0, 1.0)))
    tbl = composed_to_table(tree)
    @test compose(tbl) == tree
    atree = compose((cases = affine(td; scale = 2.0),))
    @test compose(composed_to_table(atree)) == atree

    # A chain's observed total thins by a function through the chain and a
    # Parallel's endpoints.
    seq = Sequential(Gamma(2.0, 1.0), LogNormal(0.5, 0.4))
    ts = thin(seq, p)
    @test ts isa TimeThinned
    @test occurrence_probability(ts) < 1
    @test cdf(ts, 4.0) ≈ quadgk(t -> pdf(ts, t), 0, 4.0)[1] rtol = 1.0e-5
    par = parallel(:a => Gamma(2.0, 1.0), :b => LogNormal(0.5, 0.4))
    tp = thin(par, p)
    @test all(n -> event(tp, n) isa TimeThinned, component_names(tp))

    # A branch's model density carries the detection probability.
    @test branch_logdensity(td, 2.0) ≈ log(p(2.0)) + logpdf(inner, 2.0)

    # Its moments are integrals of the probability, so a chain with one has
    # none.
    @test_throws ArgumentError mean(Sequential(td, Gamma(3.0, 1.0)))
    @test_throws ArgumentError var(Sequential(td, Gamma(3.0, 1.0)))
    @test logpdf(Sequential(td, Gamma(3.0, 1.0)), [1.5, 2.0]) isa Real
end

@testitem "Modified extension: priors on a modifier's own parameters" begin
    using Distributions
    using ComposedDistributions: unflatten, flatten, flat_dimension,
        reconstruct, uncertain, event, compose, free_leaf, extra_leaf_params,
        leaf_param_names, composed_to_table
    using ModifiedDistributions
    using ModifiedDistributions: affine, thin, modify, gate, piecewise_effect,
        Tilted, get_scale, get_shift, get_rate, get_effect, get_factor,
        get_breaks, get_multipliers
    using LogExpFunctions: logit

    # The flat vector follows the leaf's parameter order, so each case reads
    # the rebuilt leaf by accessor and checks the codec round trip.
    function codec(leaf, values)
        tree = compose((onset = leaf,))
        nt = unflatten(tree, values)
        @test flatten(tree, nt) == values
        return event(reconstruct(tree, values), :onset)
    end

    # An affine layer: the scale and the shift take priors beside the delay.
    aff = affine(Gamma(2.0, 1.0); scale = 2.0, shift = 1.0)
    @test keys(extra_leaf_params(aff)) == (:scale, :shift)
    @test extra_leaf_params(aff).scale.support == (0.0, Inf)
    @test extra_leaf_params(aff).shift.support == (-Inf, Inf)
    leaf = uncertain(
        aff; alpha = LogNormal(log(2.0), 0.2), scale = LogNormal(log(2.0), 0.2),
        shift = Normal(1.0, 0.5)
    )
    @test flat_dimension(compose((onset = leaf,))) == 3
    rebuilt = codec(leaf, [3.0, 1.5, 0.5])
    @test free_leaf(rebuilt) == Gamma(3.0, 1.0)
    @test get_scale(rebuilt) == 1.5
    @test get_shift(rebuilt) == 0.5

    # A thin factor under a prior on `thin`, over an affine layer.
    nest = thin(aff, 0.6)
    @test keys(extra_leaf_params(nest)) == (:thin, :scale, :shift)
    leaf = uncertain(nest; thin = Beta(2.0, 3.0), shift = Normal(1.0, 0.5))
    rebuilt = codec(leaf, [0.3, 2.0])
    @test get_factor(rebuilt) == 0.3
    @test get_shift(ModifiedDistributions.get_dist(rebuilt)) == 2.0
    @test get_scale(ModifiedDistributions.get_dist(rebuilt)) == 2.0

    # Two thin layers are numbered from the outermost.
    two = thin(thin(Gamma(2.0, 1.0), 0.5), 0.4)
    @test keys(extra_leaf_params(two)) == (:thin_1, :thin_2)
    leaf = uncertain(two; thin_1 = Beta(2.0, 3.0), thin_2 = Beta(3.0, 2.0))
    rebuilt = codec(leaf, [0.2, 0.9])
    @test get_factor(rebuilt) == 0.2
    @test get_factor(ModifiedDistributions.get_dist(rebuilt)) == 0.9

    # A tilt rate.
    tilted = Tilted(Gamma(2.0, 1.0), 0.2)
    @test keys(extra_leaf_params(tilted)) == (:rate,)
    leaf = uncertain(tilted; rate = Normal(0.2, 0.1))
    rebuilt = codec(leaf, [0.1])
    @test get_rate(rebuilt) == 0.1
    @test free_leaf(rebuilt) == Gamma(2.0, 1.0)

    # A scalar hazard effect.
    scalar = modify(Weibull(1.5, 2.0), 0.3)
    @test keys(extra_leaf_params(scalar)) == (:effect,)
    leaf = uncertain(scalar; effect = Normal(0.0, 0.5))
    rebuilt = codec(leaf, [-0.2])
    @test get_effect(rebuilt) == -0.2

    # A per-bin effect: one parameter per bin, any of which can take a prior.
    base = Binomial(4, 0.5)
    perbin = modify(base, [0.1, 0.2, -0.1, 0.3, 0.0]; link = logit)
    @test keys(extra_leaf_params(perbin)) ==
        (:effect_1, :effect_2, :effect_3, :effect_4, :effect_5)
    leaf = uncertain(
        perbin; effect_2 = Normal(0.0, 1.0), effect_5 = Normal(0.0, 1.0)
    )
    rebuilt = codec(leaf, [0.7, -0.4])
    @test get_effect(rebuilt) == [0.1, 0.7, -0.1, 0.3, -0.4]

    # A gate: the window takes priors, and the zero multipliers stay structure.
    g = gate(Weibull(1.5, 2.0), 1.0, 3.0)
    @test keys(extra_leaf_params(g)) == (:breaks_1, :breaks_2, :multiplier_1)
    leaf = uncertain(
        g; breaks_1 = Uniform(0.5, 1.5), breaks_2 = Uniform(2.5, 3.5)
    )
    rebuilt = codec(leaf, [1.2, 3.1])
    @test get_breaks(rebuilt) == [1.2, 3.1]
    @test get_multipliers(rebuilt) == [0.0, 1.0, 0.0]

    # A piecewise effect: every non-zero multiplier can take a prior.
    pw = modify(
        Weibull(1.5, 2.0),
        piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5])
    )
    @test keys(extra_leaf_params(pw)) ==
        (:breaks_1, :breaks_2, :multiplier_1, :multiplier_2, :multiplier_3)
    leaf = uncertain(pw; multiplier_2 = LogNormal(0.0, 0.3))
    rebuilt = codec(leaf, [1.5])
    @test get_multipliers(rebuilt) == [1.0, 1.5, 0.5]
    @test get_breaks(rebuilt) == [1.0, 3.0]

    # The parameter rows reach the table, with the support carried verbatim.
    onset = uncertain(aff; shift = Normal(1.0, 0.5))
    table = composed_to_table(compose((onset = onset,)))
    @test :shift in table.param
    @test :scale in table.param
    @test leaf_param_names(aff) == (:alpha, :theta, :scale, :shift)
end

@testitem "Modified extension: priors on a piecewise thin" begin
    using Distributions
    using ComposedDistributions: unflatten, flatten, flat_dimension,
        reconstruct, uncertain, event, compose, free_leaf, extra_leaf_params,
        sequential
    using ModifiedDistributions
    using ModifiedDistributions: get_breaks, get_prob

    d = thin(Gamma(2.0, 1.0), [1.0, 3.0], [0.2, 0.8, 0.5])
    @test keys(extra_leaf_params(d)) == (
        :thin_breaks_1, :thin_breaks_2, :thin_prob_1, :thin_prob_2,
        :thin_prob_3,
    )
    @test extra_leaf_params(d).thin_prob_2.support == (0.0, 1.0)

    leaf = uncertain(
        d; thin_breaks_1 = Uniform(0.5, 1.5), thin_prob_2 = Beta(2.0, 2.0)
    )
    tree = compose((onset = leaf,))
    @test flat_dimension(tree) == 2
    nt = unflatten(tree, [1.2, 0.6])
    @test flatten(tree, nt) == [1.2, 0.6]
    rebuilt = event(reconstruct(tree, [1.2, 0.6]), :onset)
    @test get_breaks(rebuilt) == [1.2, 3.0]
    @test get_prob(rebuilt).probabilities == [0.2, 0.6, 0.5]
    @test free_leaf(rebuilt) == Gamma(2.0, 1.0)

    # A chain thinned by breaks and probabilities collapses to its observed
    # total.
    seq = sequential(:a => Gamma(2.0, 1.0), :b => Gamma(3.0, 1.0))
    td = thin(seq, [4.0], [0.3, 0.9])
    @test td isa ModifiedDistributions.TimeThinned
    @test get_breaks(td) == [4.0]
end
