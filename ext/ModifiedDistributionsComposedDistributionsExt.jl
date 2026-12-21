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
#    one `get_dist` peel gives `free_leaf`, `uncertain_specs`,
#    `extra_leaf_params` and `shared_tag` forwarding for free, `rewrap_leaf`
#    rebuilds the modifier around a new inner delay, and `node_attributes` /
#    `from_table` carry the fixed structure through the `composed_to_table`
#    round trip. `Transformed`'s `ThinOp` is the one exception: `thin`'s
#    reporting probability is a FREE parameter, so it also plugs into the
#    core's `extra_leaf_params`/`set_extra_leaf_params` hooks as a `:thin`
#    entry, surfacing as a `:thin` row in `composed_to_table` and
#    round-tripping through `update`. The modifier payloads are read through
#    our own public accessors (`get_dist`/`get_scale`/`get_shift`/
#    `get_weight`/`get_effect`/`get_link`/`get_op`/`get_factor`) rather than
#    struct fields, so a field rename here cannot silently break this seam.
#
# Function owner: for direction 1, ModifiedDistributions (`affine` / `weight` /
# `thin` / `cumulative` / `series_transform` / `modify`); type owner is
# ComposedDistributions (`Sequential` / `Parallel`). For direction 2, function
# owner is ComposedDistributions (`rewrap_leaf`/
# `extra_leaf_params`/`set_extra_leaf_params`/`node_attributes`/`from_table`/
# `leaf_mean`/`leaf_var`/`instantiate`/`has_varying`), and `get_dist` is
# ConvolvedDistributions'. Either way the extension depends on both packages'
# types, so there is no piracy.
#
# 3. `effective_intensity`'s tree walk: a `thin` node's declared factor
# (read by `get_factor`) scaled by the reach
# probability of the tree path leading to it. Function owner is
# ModifiedDistributions (`effective_intensity`'s base case lives in
# Transformed.jl); this extension adds the recursive-descent methods over
# CD's composer types, reading the reach probability through
# `Distributions.probs` (a `Resolve`/`Compete` method CD already owns) rather
# than a new parallel probability concept.
module ModifiedDistributionsComposedDistributionsExt

import ModifiedDistributions: affine, weight, thin, cumulative,
    series_transform, modify,
    effective_intensity
import ModifiedDistributions: _declared_intensity
using ModifiedDistributions: ModifiedDistributions
using ModifiedDistributions: get_dist, Affine, Weighted, Transformed, Modified,
    TimeThinned, Tilted, ThinOp, PiecewiseEffect, PiecewiseProbability,
    get_prob, get_scale,
    get_shift, get_weight, get_effect, get_link, get_op, get_factor, get_rate
import ComposedDistributions: rewrap_leaf, extra_leaf_params,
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

# A likelihood weight on the chain's observed total. The missing-weight form
# mirrors the univariate constructor.
weight(d::Sequential, w::Real) = weight(observed_distribution(d), w)
weight(d::Sequential) = weight(observed_distribution(d))
function weight(d::Sequential, weights::AbstractVector{<:Real})
    return weight(observed_distribution(d), weights)
end

# Forward-series transforms on the chain's observed total.
thin(d::Sequential, p::Real) = thin(observed_distribution(d), p)
thin(d::Sequential, p::Function) = thin(observed_distribution(d), p)
function thin(
        d::Sequential, breaks::AbstractVector{<:Real},
        probabilities::AbstractVector{<:Real}
    )
    return thin(observed_distribution(d), breaks, probabilities)
end
cumulative(d::Sequential) = cumulative(observed_distribution(d))
function series_transform(d::Sequential, op)
    return series_transform(observed_distribution(d), op)
end

# A hazard modification of the chain's observed total.
function modify(d::Sequential, effect::Real; link = log)
    return modify(observed_distribution(d), effect; link)
end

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

# A likelihood weight on each branch endpoint. The missing-weight form mirrors
# the univariate/Sequential constructors.
weight(d::Parallel, w::Real) = _map_branches(b -> weight(b, w), d)
weight(d::Parallel) = _map_branches(weight, d)
# Per-observation weights build a `Product` per branch, which is multivariate
# and so not a valid `Parallel` branch; the form vectorises a single observed
# scalar across observations, which a multi-endpoint `Parallel` does not have.
# Weight the branches individually or collapse to a single endpoint first.
function weight(d::Parallel, ::AbstractVector{<:Real})
    throw(
        ArgumentError(
            "per-observation weights (a weight vector) are not defined for a " *
                "Parallel: each branch is an independent endpoint and vector " *
                "weighting builds a multivariate Product per branch. " *
                "Weight the branches individually, or collapse to a single " *
                "observed endpoint first."
        )
    )
end

# Forward-series transforms on each branch endpoint.
thin(d::Parallel, p::Real) = _map_branches(b -> thin(b, p), d)
thin(d::Parallel, p::Function) = _map_branches(b -> thin(b, p), d)
function thin(
        d::Parallel, breaks::AbstractVector{<:Real},
        probabilities::AbstractVector{<:Real}
    )
    return _map_branches(b -> thin(b, breaks, probabilities), d)
end
cumulative(d::Parallel) = _map_branches(cumulative, d)
function series_transform(d::Parallel, op)
    return _map_branches(b -> series_transform(b, op), d)
end

# A hazard modification of each branch endpoint.
function modify(d::Parallel, effect::Real; link = log)
    return _map_branches(b -> modify(b, effect; link), d)
end

# === Direction 2: a modified leaf inside a composed tree =====================

# Every modifier is a single wrapper layer around its inner distribution.
# ComposedDistributions peels it through `get_dist`, which is all the
# read-through hooks (`free_leaf`, `uncertain_specs`, `extra_leaf_params`,
# `shared_tag`) and `composed_to_table`'s per-layer rows need.
const _ModifierLeaf = Union{
    Affine, Weighted, Transformed, Modified, TimeThinned, Tilted,
}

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
function rewrap_leaf(d::Tilted, inner)
    return Tilted(rewrap_leaf(get_dist(d), inner), get_rate(d))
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
node_attributes(d::Tilted) = (; rate = get_rate(d))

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
function from_table(::Type{<:Tilted}, inner, attrs::NamedTuple)
    return Tilted(inner, attrs.rate)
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
                "modified moment needs numeric cumulative-hazard " *
                "integration. Draw the marginal with `rand` for a " *
                "Monte-Carlo moment, or " *
                "exclude the modified step."
        )
    )
end
function leaf_var(d::Modified)
    throw(
        ArgumentError(
            "a hazard-modified (`Modified`) leaf has no analytic " *
                "variance; the modified moment needs numeric " *
                "cumulative-hazard integration. Draw the marginal with " *
                "`rand` for a Monte-Carlo moment, or exclude the modified " *
                "step."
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
                "moments are integrals of the detection probability. " *
                "Draw the marginal with `rand` for a Monte-Carlo moment, " *
                "or exclude the " *
                "thinned step."
        )
    )
end
function leaf_var(d::TimeThinned)
    throw(
        ArgumentError(
            "a time-thinned (`TimeThinned`) leaf has no analytic variance; " *
                "its moments are integrals of the detection probability. " *
                "Draw the marginal with `rand` for a Monte-Carlo moment, " *
                "or exclude the " *
                "thinned step."
        )
    )
end

# A tilted law has no analytic moment in general, so the free leaf's moment
# would silently describe the untilted delay. Error informatively, as for
# `Modified`.
function leaf_mean(d::Tilted)
    throw(
        ArgumentError(
            "a tilted (`Tilted`) leaf has no analytic mean; draw the " *
                "marginal with `rand` for a Monte-Carlo moment, or exclude " *
                "the tilted step."
        )
    )
end
function leaf_var(d::Tilted)
    throw(
        ArgumentError(
            "a tilted (`Tilted`) leaf has no analytic variance; draw the " *
                "marginal with `rand` for a Monte-Carlo moment, or exclude " *
                "the tilted step."
        )
    )
end

# --- extra_leaf_params / set_extra_leaf_params: modifier parameters ---------
#
# A modifier's own parameters are free parameters of the leaf, so they are
# inventoried by `composed_to_table`, given priors by `uncertain` and
# round-tripped by `update`, like the inner delay's. Each layer reports what
# it owns as `name = (value, support)`; the support is metadata for a
# downstream transform. A name used by one layer stays plain (`:thin`,
# `:shift`), and a name used by several layers is numbered from the outermost
# (`:thin_1`, `:thin_2`). The other extras of the innermost leaf follow.
#
#   layer                    parameters
#   -----------------------  ------------------------------------------------
#   `affine`                 `scale` (0, Inf), `shift`
#   `thin` (a factor)        `thin` (0, 1)
#   `tilt`                   `rate`
#   `modify`, scalar effect  `effect`
#   `modify`, per-bin effect `effect_1`, `effect_2`, ...
#   `modify`, piecewise      `breaks_1`, ..., and the non-zero `multiplier_i`
#
# A function effect or thin probability carries no parameters, and a zero
# multiplier is structure (a `gate` is zero outside its window), so neither is
# listed.

_extra(value, support) = (; value, support)

# What a layer owns: the names of its parameters and, in the same order, each
# one's `(value, support)`. Both are vectors, because a per-bin or piecewise
# effect has as many parameters as it has entries.
_own_names(::Affine) = [:scale, :shift]
_own_names(::Tilted) = [:rate]
_own_names(::Transformed{<:Any, <:ThinOp}) = [:thin]
_own_names(d::Modified) = _effect_names(get_effect(d))
_own_names(::Union{Weighted, Transformed}) = Symbol[]
_own_names(d::TimeThinned) = _prob_names(get_prob(d))

_numbered(name::Symbol, n::Integer) = [Symbol(name, :_, i) for i in 1:n]
_prob_names(::Function) = Symbol[]
function _prob_names(f::PiecewiseProbability)
    return vcat(
        _numbered(:thin_breaks, length(f.breaks)),
        _numbered(:thin_prob, length(f.probabilities))
    )
end

_effect_names(::Real) = [:effect]
_effect_names(::Function) = Symbol[]
_effect_names(effect::AbstractVector) = _numbered(:effect, length(effect))
function _effect_names(effect::PiecewiseEffect)
    return vcat(
        _numbered(:breaks, length(effect.breaks)),
        _numbered(:multiplier, count(!iszero, effect.multipliers))
    )
end

function _own_params(d::Affine)
    return [_extra(get_scale(d), (0.0, Inf)), _extra(get_shift(d), (-Inf, Inf))]
end
_own_params(d::Tilted) = [_extra(get_rate(d), (-Inf, Inf))]
function _own_params(d::Transformed{<:Any, <:ThinOp})
    return [_extra(get_factor(d), (0.0, 1.0))]
end
_own_params(d::Modified) = _effect_params(get_effect(d))
_own_params(::Union{Weighted, Transformed}) = Any[]
_own_params(d::TimeThinned) = _prob_params(get_prob(d))

_prob_params(::Function) = Any[]
function _prob_params(f::PiecewiseProbability)
    breaks = [_extra(b, (-Inf, Inf)) for b in f.breaks]
    probabilities = [_extra(p, (0.0, 1.0)) for p in f.probabilities]
    return vcat(breaks, probabilities)
end

_effect_params(effect::Real) = [_extra(effect, (-Inf, Inf))]
_effect_params(::Function) = Any[]
function _effect_params(effect::AbstractVector)
    return [_extra(v, (-Inf, Inf)) for v in effect]
end
function _effect_params(effect::PiecewiseEffect)
    breaks = [_extra(b, (-Inf, Inf)) for b in effect.breaks]
    multipliers = [
        _extra(m, (0.0, Inf)) for m in effect.multipliers if !iszero(m)
    ]
    return vcat(breaks, multipliers)
end

# The layers of a modifier stack, outermost first, and the leaf under them.
_layers(d::_ModifierLeaf) = (d, _layers(get_dist(d))...)
_layers(_) = ()
_base_leaf(d::_ModifierLeaf) = _base_leaf(get_dist(d))
_base_leaf(d) = d

# The key of each layer's parameters in the stack: a name that occurs once stays
# plain, and one that occurs on several layers is numbered from the outermost.
function _stack_keys(names_by_layer)
    total = Dict{Symbol, Int}()
    for layer in names_by_layer, name in layer
        total[name] = get(total, name, 0) + 1
    end
    seen = Dict{Symbol, Int}()
    return map(names_by_layer) do layer
        map(layer) do name
            total[name] == 1 && return name
            seen[name] = get(seen, name, 0) + 1
            return Symbol(name, :_, seen[name])
        end
    end
end

function extra_leaf_params(d::_ModifierLeaf)
    layers = _layers(d)
    names = reduce(vcat, _stack_keys(map(_own_names, layers)); init = Symbol[])
    params = reduce(vcat, map(_own_params, layers); init = Any[])
    own = NamedTuple{Tuple(names)}(Tuple(params))
    return merge(own, extra_leaf_params(_base_leaf(d)))
end

# A layer rebuilt around a new inner leaf from the values for its keys `ks`.
# Every parameter is supplied (the codec always supplies all of them), which
# keeps each value's type as given, so the rebuild is type-stable under AD.
function _with_own(d::Affine, inner, vals, ks)
    return affine(inner; scale = vals[ks[1]], shift = vals[ks[2]])
end
_with_own(::Tilted, inner, vals, ks) = Tilted(inner, vals[ks[1]])
function _with_own(::Transformed{<:Any, <:ThinOp}, inner, vals, ks)
    return Transformed(inner, ThinOp(vals[ks[1]]))
end
function _with_own(d::Modified, inner, vals, ks)
    return modify(
        inner, _effect_with(get_effect(d), vals, ks); link = get_link(d)
    )
end
_with_own(d::Weighted, inner, _, _) = Weighted(inner, get_weight(d))
_with_own(d::Transformed, inner, _, _) = Transformed(inner, get_op(d))
function _with_own(d::TimeThinned, inner, vals, ks)
    return TimeThinned(inner, _prob_with(get_prob(d), vals, ks))
end

_prob_with(f::Function, _, _) = f
function _prob_with(f::PiecewiseProbability, vals, ks)
    nbreaks = length(f.breaks)
    breaks = [vals[ks[i]] for i in 1:nbreaks]
    probabilities = [vals[ks[i]] for i in (nbreaks + 1):length(ks)]
    return PiecewiseProbability(breaks, probabilities)
end

_effect_with(::Real, vals, ks) = vals[ks[1]]
_effect_with(effect::Function, _, _) = effect
_effect_with(::AbstractVector, vals, ks) = [vals[k] for k in ks]
function _effect_with(effect::PiecewiseEffect, vals, ks)
    nbreaks = length(effect.breaks)
    breaks = [vals[ks[i]] for i in 1:nbreaks]
    free = [vals[ks[i]] for i in (nbreaks + 1):length(ks)]
    return PiecewiseEffect(breaks, _fill_multipliers(effect.multipliers, free))
end

# The multipliers with each non-zero entry replaced, in order, by `free`.
function _fill_multipliers(old, free)
    out = similar(old, promote_type(eltype(old), eltype(free)))
    next = 0
    for i in eachindex(old)
        out[i] = iszero(old[i]) ? zero(eltype(out)) : free[next += 1]
    end
    return out
end

# The empty-`NamedTuple` method disambiguates this from the core's generic
# `set_extra_leaf_params(leaf, ::NamedTuple{()})`.
set_extra_leaf_params(d::_ModifierLeaf, ::NamedTuple{()}) = d

# The base leaf takes the keys of its own `extra_leaf_params`, which its type
# fixes, and the layers are rebuilt from the inside out by recursion over the
# layer tuple, so the rebuilt stack has a concrete type.
function set_extra_leaf_params(d::_ModifierLeaf, vals::NamedTuple)
    layers = _layers(d)
    base = _base_leaf(d)
    leaf_vals = _leaf_vals(vals, extra_leaf_params(base))
    leaf = set_extra_leaf_params(base, leaf_vals)
    return _rebuild(layers, _stack_keys(map(_own_names, layers)), leaf, vals)
end

_leaf_vals(vals, ::NamedTuple{names}) where {names} = NamedTuple{names}(vals)

_rebuild(::Tuple{}, _, leaf, _) = leaf
function _rebuild(layers::Tuple, keys_by_layer, leaf, vals)
    inner = _rebuild(Base.tail(layers), Base.tail(keys_by_layer), leaf, vals)
    return _with_own(first(layers), inner, vals, first(keys_by_layer))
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
    return log(get_factor(d)) + branch_logdensity(get_dist(d), t)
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
function instantiate(d::Tilted, ctx::AbstractContext)
    return Tilted(instantiate(get_dist(d), ctx), get_rate(d))
end
function instantiate(d::Modified, ctx::AbstractContext)
    return modify(
        instantiate(get_dist(d), ctx), get_effect(d); link = get_link(d)
    )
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
# the path is exhausted (the declared factor at an empty path).
function effective_intensity(
        tree::Union{Sequential, Parallel, Choose}, path::Tuple
    )
    isempty(path) && return _declared_intensity(tree)
    name = first(path)
    return effective_intensity(event(tree, name), Base.tail(path))
end

function effective_intensity(tree::AbstractOneOf, path::Tuple)
    isempty(path) && return _declared_intensity(tree)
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
