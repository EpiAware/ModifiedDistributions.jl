# ModifiedDistributions × ComposedDistributions
#
# This extension is the ONE seam between the two packages (ComposedDistributions
# carries no reverse extension of its own): it owns both directions of interop.
#
# 1. A modifier applied to a composed tree. A composed `Sequential` chain
#    observes one scalar quantity — `observed_distribution`, the convolved
#    total of its steps — so a modifier applied to the chain modifies that
#    observed quantity: the chain collapses first, then the modifier wraps the
#    resulting univariate distribution. The univariate composers (`Resolve`,
#    `Compete`, `Choose`, a `Convolved`) need no methods here: the modifier
#    constructors accept any `UnivariateDistribution` directly. A `Parallel`
#    has several INDEPENDENT observed endpoints and no single observed scalar,
#    so a modifier applied to it is mapped over every branch: the same
#    modifier wraps each endpoint and the result is a `Parallel` of the
#    modified branches with the branch names preserved.
#
# 2. A modified leaf (`Affine` / `Weighted` / `Transformed` / `Modified` /
#    `TimeThinned`)
#    INSIDE a composed tree. Its modification (scale/shift, likelihood weight,
#    forward op, hazard effect)
#    is fixed structure, not a free parameter, so it is a leaf-wrapper layer:
#    one `inner_dist` peel gives `free_leaf`, `uncertain_specs`,
#    `extra_leaf_params` and `shared_tag` forwarding for free, `rewrap_leaf`
#    rebuilds the modifier around a new inner delay, and `node_attributes` /
#    `from_table` carry the fixed structure through the `composed_to_table`
#    round trip. `Transformed`'s `ThinOp` is the one exception: `thin`'s
#    reporting probability is a FREE parameter, so it also plugs into the
#    core's `extra_leaf_params`/`set_extra_leaf_params` hooks as a `:thin`
#    entry, surfacing as a `:thin` row in `composed_to_table` and
#    round-tripping through `update`. The modifier payloads are read through
#    our own public accessors (`get_dist`/`get_scale`/`get_shift`/
#    `get_weight`/`get_effect`/`get_link`/`get_op`/`get_factor`) rather than struct
#    fields, so a field rename here cannot silently break this seam.
#
# Function owner: for direction 1, ModifiedDistributions (`affine` / `weight` /
# `thin` / `cumulative` / `series_transform` / `modify`); type owner is
# ComposedDistributions (`Sequential` / `Parallel`). For direction 2, function
# owner is ComposedDistributions (`inner_dist`/`rewrap_leaf`/
# `extra_leaf_params`/`set_extra_leaf_params`/`node_attributes`/`from_table`/
# `leaf_mean`/`leaf_var`/`instantiate`/`has_varying`), and `get_dist` is
# ConvolvedDistributions'. Either way the extension depends on both packages'
# types, so there is no piracy.
#
# 3. `effective_intensity`'s tree walk: a `thin` node's declared factor
# (read by ModifiedDistributions' own `intensity`) scaled by the reach
# probability of the tree path leading to it. Function owner is
# ModifiedDistributions (`effective_intensity`'s base case lives in
# Transformed.jl); this extension adds the recursive-descent methods over
# CD's composer types, reading the reach probability through
# `Distributions.probs` (a `Resolve`/`Compete` method CD already owns) rather
# than a new parallel probability concept.
module ModifiedDistributionsComposedDistributionsExt

import ModifiedDistributions: affine, weight, thin, cumulative,
    series_transform, modify,
    effective_intensity, intensity
using ModifiedDistributions: ModifiedDistributions
using ModifiedDistributions: get_dist, Affine, Weighted, Transformed, Modified,
    TimeThinned, ThinOp, get_prob, get_scale, get_shift, get_weight, get_effect,
    get_link, get_op, get_factor
import ComposedDistributions: inner_dist, rewrap_leaf, extra_leaf_params,
    branch_logdensity,
    set_extra_leaf_params, node_attributes, from_table,
    leaf_mean, leaf_var, instantiate, has_varying
using ComposedDistributions: Sequential, Parallel, observed_distribution,
    AbstractContext
# Public composer interface for rebuilding a `Parallel` over modified branches:
# `component_names` reads the ordered branch names, `event` fetches a named
# branch, and the `parallel` constructor reassembles a `Parallel` from
# `name => branch` pairs, preserving the branch names and order.
using ComposedDistributions: parallel, component_names, event
# The one_of abstract supertype and the data-selected disjunction, needed by
# `effective_intensity`'s tree walk.
using ComposedDistributions: AbstractOneOf, Choose
using ComposedDistributions: ComposedDistributions
using Distributions: mean, var, probs, Continuous, Discrete

# === Direction 1: a modifier applied to a composed tree =====================

# An affine transform of the chain's observed total.
function affine(d::Sequential; scale::Real = 1, shift::Real = 0)
    return affine(observed_distribution(d); scale, shift)
end

# A likelihood weight on the chain's observed total. The `nothing` and
# missing-weight forms mirror the univariate constructors.
weight(d::Sequential, w::Real) = weight(observed_distribution(d), w)
weight(d::Sequential) = weight(observed_distribution(d))
weight(d::Sequential, ::Nothing) = d
function weight(d::Sequential, weights::AbstractVector{<:Real})
    return weight(observed_distribution(d), weights)
end

# Forward-series transforms on the chain's observed total.
thin(d::Sequential, p::Real) = thin(observed_distribution(d), p)
thin(d::Sequential, p::Function) = thin(observed_distribution(d), p)
thin(d::Sequential, ::Nothing) = d
cumulative(d::Sequential) = cumulative(observed_distribution(d))
series_transform(d::Sequential, op) = series_transform(observed_distribution(d), op)

# A hazard modification of the chain's observed total. The `nothing` form
# mirrors the univariate constructor.
function modify(d::Sequential, effect::Real; link = log)
    return modify(observed_distribution(d), effect; link)
end
modify(d::Sequential, ::Nothing) = d

# --- Parallel: map the modifier over every independent endpoint ---
#
# A `Parallel` has no single observed scalar, so a modifier applies to ALL of
# its independent branches: wrap each branch with the same modifier and rebuild
# a `Parallel` of the modified branches. Reassembling through the public
# `parallel(name => branch, ...)` constructor over `component_names` / `event`
# restores the branch names in order, so labels are preserved; each branch may
# itself be a leaf, a nested `Sequential`/`Parallel`, or a univariate one_of
# composer, so the per-branch call reuses the Sequential methods above and the
# univariate constructors.
function _map_branches(f, d::Parallel)
    return parallel(
        (
            name => f(event(d, name))
                for name in component_names(d)
        )...
    )
end

# An affine transform of each branch endpoint.
function affine(d::Parallel; scale::Real = 1, shift::Real = 0)
    return _map_branches(b -> affine(b; scale, shift), d)
end

# A likelihood weight on each branch endpoint. The `nothing` and missing-weight
# forms mirror the univariate/Sequential constructors.
weight(d::Parallel, w::Real) = _map_branches(b -> weight(b, w), d)
weight(d::Parallel) = _map_branches(weight, d)
weight(d::Parallel, ::Nothing) = d
# Per-observation weights build a `Product` per branch, which is multivariate
# and so not a valid `Parallel` branch; the form vectorises a single observed
# scalar across observations, which a multi-endpoint `Parallel` does not have.
# Weight the branches individually or collapse to a single endpoint first.
function weight(d::Parallel, ::AbstractVector{<:Real})
    throw(
        ArgumentError(
            "per-observation weights (a weight vector) are not defined for a " *
                "Parallel: each branch is an independent endpoint and vector " *
                "weighting builds a multivariate Product per branch. Weight the " *
                "branches individually, or collapse to a single observed endpoint " *
                "first."
        )
    )
end

# Forward-series transforms on each branch endpoint.
thin(d::Parallel, p::Real) = _map_branches(b -> thin(b, p), d)
thin(d::Parallel, p::Function) = _map_branches(b -> thin(b, p), d)
thin(d::Parallel, ::Nothing) = d
cumulative(d::Parallel) = _map_branches(cumulative, d)
series_transform(d::Parallel, op) = _map_branches(b -> series_transform(b, op), d)

# A hazard modification of each branch endpoint. The `nothing` form mirrors the
# univariate/Sequential constructor.
function modify(d::Parallel, effect::Real; link = log)
    return _map_branches(b -> modify(b, effect; link), d)
end
modify(d::Parallel, ::Nothing) = d

# === Direction 2: a modified leaf inside a composed tree =====================

# Every modifier is a single wrapper layer around its inner distribution. This
# one peel is all the read-through hooks (`free_leaf`, `uncertain_specs`,
# `extra_leaf_params`, `shared_tag`) and `composed_to_table`'s per-layer rows
# need.
const _ModifierLeaf = Union{Affine, Weighted, Transformed, Modified, TimeThinned}

inner_dist(d::_ModifierLeaf) = get_dist(d)

# --- rewrap_leaf: rebuild the modifier around a new inner delay --------------

function rewrap_leaf(d::Affine, inner)
    return affine(
        rewrap_leaf(get_dist(d), inner);
        scale = get_scale(d), shift = get_shift(d)
    )
end
function rewrap_leaf(d::Weighted, inner)
    return Weighted(rewrap_leaf(get_dist(d), inner), get_weight(d))
end
function rewrap_leaf(d::Transformed, inner)
    return Transformed(rewrap_leaf(get_dist(d), inner), get_op(d))
end
function rewrap_leaf(d::Modified, inner)
    return modify(
        rewrap_leaf(get_dist(d), inner), get_effect(d);
        link = get_link(d)
    )
end

function rewrap_leaf(d::TimeThinned, inner)
    return TimeThinned(rewrap_leaf(get_dist(d), inner), get_prob(d))
end

# --- node_attributes / from_table: the table round trip ---------------------
#
# Each modifier's fixed structure is one `:attribute` row per field, and
# `from_table` re-applies the layer around the rebuilt inner distribution from
# exactly those attributes. A `ThinOp`'s factor rides inside the `op`
# attribute so the layer can be rebuilt; its free value is the `:thin`
# parameter row, which the `update` pass of `compose(table)` then applies.

node_attributes(d::Affine) = (; scale = get_scale(d), shift = get_shift(d))
node_attributes(d::Weighted) = (; weight = get_weight(d))
node_attributes(d::Transformed) = (; op = get_op(d))
node_attributes(d::Modified) = (; effect = get_effect(d), link = get_link(d))
node_attributes(d::TimeThinned) = (; prob = get_prob(d))

function from_table(::Type{<:Affine}, inner, attrs::NamedTuple)
    return affine(inner; scale = attrs.scale, shift = attrs.shift)
end
function from_table(::Type{<:Weighted}, inner, attrs::NamedTuple)
    return Weighted(inner, attrs.weight)
end
function from_table(::Type{<:Transformed}, inner, attrs::NamedTuple)
    return Transformed(inner, attrs.op)
end
function from_table(::Type{<:Modified}, inner, attrs::NamedTuple)
    return modify(inner, attrs.effect; link = attrs.link)
end
function from_table(::Type{<:TimeThinned}, inner, attrs::NamedTuple)
    return TimeThinned(inner, attrs.prob)
end

# --- overall moments: use the modifier's own moment, not the free leaf's -----
#
# The per-leaf moment defaults to `mean(free_leaf(leaf))`, which is the free
# delay's: right for the parameter surface, but wrong for a moment when the
# modifier itself changes the distribution. `Affine` has correct analytic
# moments (`scale*mean + shift`, `scale^2*var`) and its `rand` honours the
# transform, so its overall moment must too. `Weighted` / `Transformed`
# delegate their moments straight to the inner delay, so their free-leaf
# moment already agrees and needs no method.

leaf_mean(d::Affine) = mean(d)
leaf_var(d::Affine) = var(d)

# `Modified` has no analytic moment (the modified moment needs numeric
# cumulative-hazard integration), and the peel reaches the inner delay, so the
# default `mean(free_leaf(d))` would silently return the UNMODIFIED delay's
# moment, understating the hazard modification. Error informatively instead:
# a chain containing a hazard-modified step has no overall moment (draw the
# marginal with `rand` instead).
function leaf_mean(d::Modified)
    throw(
        ArgumentError(
            "a hazard-modified (`Modified`) leaf has no analytic mean; the " *
                "modified moment needs numeric cumulative-hazard integration. " *
                "Draw the marginal with `rand` for a Monte-Carlo moment, or " *
                "exclude the modified step."
        )
    )
end
function leaf_var(d::Modified)
    throw(
        ArgumentError(
            "a hazard-modified (`Modified`) leaf has no analytic variance; the " *
                "modified moment needs numeric cumulative-hazard integration. " *
                "Draw the marginal with `rand` for a Monte-Carlo moment, or " *
                "exclude the modified step."
        )
    )
end

# A time-thinned law is defective, and its mass and conditional moments are
# integrals of the detection probability, so the free leaf's moment would
# silently describe the unthinned delay. Error informatively, as for `Modified`.
function leaf_mean(d::TimeThinned)
    throw(
        ArgumentError(
            "a time-thinned (`TimeThinned`) leaf has no analytic mean; its " *
                "moments are integrals of the detection probability. Draw the " *
                "marginal with `rand` for a Monte-Carlo moment, or exclude the " *
                "thinned step."
        )
    )
end
function leaf_var(d::TimeThinned)
    throw(
        ArgumentError(
            "a time-thinned (`TimeThinned`) leaf has no analytic variance; its " *
                "moments are integrals of the detection probability. Draw the " *
                "marginal with `rand` for a Monte-Carlo moment, or exclude the " *
                "thinned step."
        )
    )
end

# --- extra_leaf_params / set_extra_leaf_params: the thin factor -------------
#
# `thin(d, p)` (a `Transformed` carrying a `ThinOp`) is NOT fixed structure:
# `p` enters the per-record likelihood, so it is inventoried by
# `composed_to_table` and round-tripped by `update` like any other leaf
# parameter, as a `:thin` entry on `[0, 1]`. Every other modifier layer
# forwards its inner leaf's extras through the `inner_dist` peel above.

# Nested thin layers each carry a factor, so they are keyed by position
# (`ModifiedDistributions.thin_layer_key`): the outermost is `:thin_1`, and a
# single layer keeps `:thin`. The factors come from the one accessor,
# `ModifiedDistributions.thin_factors`, and the other extras of the inner
# leaf follow them.
function extra_leaf_params(d::Transformed{<:Any, <:ThinOp})
    factors = ModifiedDistributions.thin_factors(d)
    n = length(factors)
    names = ntuple(i -> ModifiedDistributions.thin_layer_key(i, n), n)
    own = NamedTuple{names}(map(f -> (value = f, support = (0.0, 1.0)), factors))
    return merge(own, _drop_thin(extra_leaf_params(get_dist(d))))
end

_is_thin_key(k::Symbol) = k === :thin || startswith(String(k), "thin_")
function _drop_thin(extras::NamedTuple)
    ks = filter(!_is_thin_key, collect(keys(extras)))
    return NamedTuple{Tuple(ks)}(Tuple(extras[k] for k in ks))
end

# The setter has no peel, so each layer rebuilds itself around the updated
# inner leaf. The empty-`NamedTuple` identity methods disambiguate these from
# the core's generic `set_extra_leaf_params(leaf, ::NamedTuple{()})`.
set_extra_leaf_params(d::Affine, ::NamedTuple{()}) = d
set_extra_leaf_params(d::Weighted, ::NamedTuple{()}) = d
set_extra_leaf_params(d::Modified, ::NamedTuple{()}) = d
set_extra_leaf_params(d::Transformed, ::NamedTuple{()}) = d
set_extra_leaf_params(d::TimeThinned, ::NamedTuple{()}) = d

function set_extra_leaf_params(d::Affine, vals::NamedTuple)
    return affine(
        set_extra_leaf_params(get_dist(d), vals);
        scale = get_scale(d), shift = get_shift(d)
    )
end
function set_extra_leaf_params(d::Weighted, vals::NamedTuple)
    return Weighted(set_extra_leaf_params(get_dist(d), vals), get_weight(d))
end
function set_extra_leaf_params(d::Modified, vals::NamedTuple)
    return modify(
        set_extra_leaf_params(get_dist(d), vals),
        get_effect(d); link = get_link(d)
    )
end
function set_extra_leaf_params(d::TimeThinned, vals::NamedTuple)
    return TimeThinned(set_extra_leaf_params(get_dist(d), vals), get_prob(d))
end
function set_extra_leaf_params(d::Transformed, vals::NamedTuple)
    op = get_op(d)
    op isa ThinOp || return Transformed(set_extra_leaf_params(get_dist(d), vals), op)
    n = length(ModifiedDistributions.thin_factors(d))
    thins = [vals[ModifiedDistributions.thin_layer_key(i, n)] for i in 1:n]
    rest = _drop_thin(vals)
    m = n - 1
    inner_keys = ntuple(i -> ModifiedDistributions.thin_layer_key(i, m), m)
    inner_vals = merge(NamedTuple{inner_keys}(Tuple(thins[2:end])), rest)
    inner = m == 0 && isempty(rest) ? get_dist(d) :
        set_extra_leaf_params(get_dist(d), inner_vals)
    return Transformed(inner, ThinOp(first(thins)))
end

# --- branch_logdensity: the model density, without the likelihood weight ----
#
# A `Weighted` law's `logpdf` is `w * logpdf` (a likelihood weight on the
# record), but its `cdf` and `pdf` are the base's. The one_of nodes (`Compete`,
# `Resolve`) read a branch's model density through `branch_logdensity`, so the
# weight is peeled here and the race and mixture quantities ignore it, while the
# per-record likelihood keeps it. The other wrappers pass the peel through to
# their inner law on the same change of variables as their `logpdf`.
branch_logdensity(d::Weighted, t::Real) = branch_logdensity(get_dist(d), t)
function branch_logdensity(d::Affine{<:Any, <:Real, Continuous}, t::Real)
    return branch_logdensity(get_dist(d), (t - get_shift(d)) / get_scale(d)) -
        log(get_scale(d))
end
function branch_logdensity(d::Affine{<:Any, <:Real, Discrete}, t::Real)
    return branch_logdensity(get_dist(d), (t - get_shift(d)) / get_scale(d))
end
branch_logdensity(d::Transformed, t::Real) = branch_logdensity(get_dist(d), t)
# A time-thinned branch carries its detection probability at the event time.
function branch_logdensity(d::TimeThinned, t::Real)
    return log(get_prob(d)(t)) + branch_logdensity(get_dist(d), t)
end
# A thinned branch is a defective law: its model density carries the thinning
# probability, unlike a likelihood weight.
function branch_logdensity(d::Transformed{<:Any, <:ThinOp}, t::Real)
    return log(get_factor(get_op(d))) + branch_logdensity(get_dist(d), t)
end

# --- instantiate / has_varying: resolve a Varying leaf through a modifier ---
#
# Neither is a read-through peel hook: `has_varying` is a tree predicate and
# `instantiate` rebuilds, so both stay explicit (mirroring CD's `Censored`).
# Without them a modifier around a `Varying` leaf would fall to the identity
# `instantiate`, silently scoring against the reference.

function instantiate(d::Affine, ctx::AbstractContext)
    return affine(
        instantiate(get_dist(d), ctx);
        scale = get_scale(d), shift = get_shift(d)
    )
end
function instantiate(d::Weighted, ctx::AbstractContext)
    return Weighted(instantiate(get_dist(d), ctx), get_weight(d))
end
function instantiate(d::Transformed, ctx::AbstractContext)
    return Transformed(instantiate(get_dist(d), ctx), get_op(d))
end
function instantiate(d::TimeThinned, ctx::AbstractContext)
    return TimeThinned(instantiate(get_dist(d), ctx), get_prob(d))
end
function instantiate(d::Modified, ctx::AbstractContext)
    return modify(instantiate(get_dist(d), ctx), get_effect(d); link = get_link(d))
end

has_varying(d::_ModifierLeaf) = has_varying(get_dist(d))

# === Direction 3: effective_intensity's tree walk ==========================
#
# `effective_intensity(tree, path)` descends `path` one name per step,
# recursing into the named child and multiplying in the reach probability of
# taking that branch. An `AbstractOneOf` (`Resolve`/`Compete`) ancestor
# multiplies in `Distributions.probs(tree)[name]`: `Resolve`'s declared
# branch probability, or `Compete`'s hazard-DERIVED per-cause winning
# probability -- already the fraction of the node's kernel mass surviving
# the competing causes above it, since that is exactly what the racing-hazard
# split integrates out. A `Sequential`/`Parallel` ancestor contributes no
# discount (every child always executes); neither does a `Choose` (the active
# alternative is picked by DATA, not a modelled probability). Recursion
# bottoms out at `ModifiedDistributions`' own base case (Transformed.jl) once
# the path is exhausted (`intensity(tree)` at an empty path).
function effective_intensity(
        tree::Union{Sequential, Parallel, Choose}, path::Tuple
    )
    isempty(path) && return intensity(tree)
    name = first(path)
    return effective_intensity(event(tree, name), Base.tail(path))
end

function effective_intensity(tree::AbstractOneOf, path::Tuple)
    isempty(path) && return intensity(tree)
    name = first(path)
    # `event` validates `name` (a clear ArgumentError naming the valid
    # children for an unknown branch) before the reach discount is read, so
    # a bad path name fails the same way it does for the pass-through
    # composers rather than a raw NamedTuple field error from `probs`.
    child = event(tree, name)
    branch_reach = probs(tree)[name]
    return branch_reach * effective_intensity(child, Base.tail(path))
end

end # module
