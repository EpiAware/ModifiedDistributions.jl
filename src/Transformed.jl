# Forward-transform leaves: a generic transform with thin / cumulative.
#
# A forward transform carries a deterministic operation intended for the count
# series a downstream convolution layer produces. It is the forward dual of
# `Weighted` (which touches `logpdf` only): a forward transform is transparent to
# `logpdf`, delegating every distribution method to the inner distribution, and
# materialises only when a series is passed through its op.
#
# One node type, `Transformed`, carries an op. `thin` and `cumulative` are
# specialised constructors over it with typed ops (so the factor stays
# introspectable and validated); the generic `series_transform(d, f)` accepts any
# callable `series -> series` as an escape hatch.
#
# `thin` is mid-migration upstream to a `resolve` + `NoEvent` special case
# (CensoredDistributions.jl#626); the modifier form is kept here.

# The ops.

@doc "

The forward op carried by [`thin`](@ref): multiply a downstream count
series by a fixed factor (thinning / rescaling of expected counts).
`factor` is the public field, so downstream packages can dispatch on
`Transformed{D, <:ThinOp}` and read or rebuild the factor.

# See also
- [`thin`](@ref): the constructor verb.
"
struct ThinOp{T <: Real}
    "The fixed multiplicative factor applied to the series."
    factor::T
end

@doc "

The forward op carried by [`cumulative`](@ref): accumulate a downstream
count series with a running sum.

# See also
- [`cumulative`](@ref): the constructor verb.
"
struct CumulativeOp end

# Apply one op to a series. A bare callable is its own op (the escape hatch).
_apply_op(op::ThinOp, series) = op.factor .* series
_apply_op(::CumulativeOp, series) = cumsum(series)
_apply_op(op, series) = op(series)

# The op's display parameters (only a numeric factor surfaces; others are pure).
_op_params(op::ThinOp) = (op.factor,)
_op_params(op) = ()

# The generic node.

@doc "

A distribution carrying a forward-transform op, intended for a count series a
downstream convolution layer produces. Transparent to `logpdf` and to every
other distribution method (they delegate to the inner distribution). Construct
with the generic [`series_transform`](@ref) or the specialised [`thin`](@ref) /
[`cumulative`](@ref).

# See also
- [`series_transform`](@ref), [`thin`](@ref), [`cumulative`](@ref): constructors
"
struct Transformed{D, Op, S <: ValueSupport} <:
    AbstractModifiedDistribution{Univariate, S}
    "The inner distribution."
    dist::D
    "The forward op applied to a convolved series."
    op::Op

    function Transformed(dist::D, op::Op) where {D, Op}
        _check_base_dist(dist)
        return new{D, Op, _value_support(D)}(dist, op)
    end
end

@doc "

Map a distribution's convolved count series through a forward op.

`series_transform(d, op)` carries `op` (a [`thin`](@ref)/[`cumulative`](@ref) op or any
callable `series -> series`) intended for the series a downstream convolution
layer produces. Transparent to `logpdf`. Prefer [`thin`](@ref) /
[`cumulative`](@ref) for the common cases; use `series_transform` for an
arbitrary deterministic series map. Named `series_transform` so it does not
clash with `DataFrames.transform`.

# Arguments
- `d`: the inner distribution.
- `op`: a forward op or a callable `series -> series`.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = series_transform(Gamma(2.0, 1.0), s -> 0.5 .* s)
logpdf(d, 2.0) == logpdf(Gamma(2.0, 1.0), 2.0)

# output

true
```

# See also
- [`thin`](@ref), [`cumulative`](@ref): specialised forward transforms
"
series_transform(d, op) = Transformed(d, op)

@doc "

Thin a distribution's forward count by a probability `p`.

`thin(d, p)` is [`series_transform`](@ref) with a fixed factor `p ∈ [0, 1]` intended to
be multiplied into a downstream count series (e.g. ascertainment of cases, the
infection fatality ratio for deaths). Transparent to `logpdf`. `thin(d, nothing)`
returns `d` unchanged. For count-series convolutions directly, pass
`gain = p` on `Convolution` or `Recurrence` in
[ComposableRecurrences.jl](https://github.com/EpiAware/ComposableRecurrences.jl).

# Arguments
- `d`: the inner distribution.
- `p`: the thinning probability in ``[0, 1]``.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = thin(LogNormal(1.5, 0.5), 0.3)
logpdf(d, 2.0) == logpdf(LogNormal(1.5, 0.5), 2.0)

# output

true
```

# See also
- [`series_transform`](@ref): the generic forward transform
- [`cumulative`](@ref): cumulative-sum a series
"
function thin(dist, p::Real)
    (zero(p) <= p <= one(p)) ||
        throw(ArgumentError("thin probability must be in [0, 1]"))
    return Transformed(dist, ThinOp(p))
end

thin(dist, ::Nothing) = dist

@doc "

Name of the `i`-th thin factor among `n` nested `thin` layers.

Layers are numbered from the outermost (`i = 1`) inwards.
A single layer keeps the plain name `:thin`.
Two or more layers are named `:thin_1`, `:thin_2`, and so on, so that none of
the factors is dropped or overwritten when the leaf is written to a table.

# Arguments
- `i`: the layer index, `1` for the outermost.
- `n`: the number of nested thin layers.

# Examples
```jldoctest
using ModifiedDistributions

(ModifiedDistributions.thin_layer_key(1, 1),
    ModifiedDistributions.thin_layer_key(2, 3))

# output

(:thin, :thin_2)
```
"
thin_layer_key(i::Integer, n::Integer) = n == 1 ? :thin : Symbol(:thin_, i)

@doc "

Accumulate a distribution's forward count series.

`cumulative(d)` is [`series_transform`](@ref) with a running-sum op intended
for a downstream count series, giving cumulative counts (cumulative
incidence, cumulative deaths). Transparent to `logpdf`. For count-series
convolutions directly, apply `cumsum(Convolution(...)(x))` with
[ComposableRecurrences.jl](https://github.com/EpiAware/ComposableRecurrences.jl).

# Arguments
- `d`: the inner distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = cumulative(Gamma(2.0, 1.0))
logpdf(d, 2.0) == logpdf(Gamma(2.0, 1.0), 2.0)

# output

true
```

# See also
- [`series_transform`](@ref): the generic forward transform
- [`thin`](@ref): a fixed forward factor
"
cumulative(dist) = Transformed(dist, CumulativeOp())

# Transparency: delegate every distribution method to the inner distribution.

for f in (
        :minimum, :maximum, :mean, :var, :std, :mode, :median,
        :skewness, :kurtosis, :entropy,
    )
    @eval Distributions.$f(d::Transformed) = Distributions.$f(d.dist)
end

for f in (:pdf, :logpdf, :quantile)
    @eval Distributions.$f(d::Transformed, x::Real) = Distributions.$f(d.dist, x)
end
Distributions.invlogccdf(d::Transformed, x::Real) = _invlogccdf(d.dist, x)
# The cdf family goes through the AD-safe hooks so a wrapped Gamma (or any base
# with AD-safe methods) differentiates under every AD backend.
for f in (:cdf, :logcdf, :ccdf, :logccdf)
    hook = Symbol(f, :_ad_safe)
    @eval Distributions.$f(d::Transformed, x::Real) = $hook(d.dist, x)
end

# Batched observations delegate the whole vector to the inner distribution
# in one call when it declares a specialised batched method (e.g. a
# convolved distribution's single-solve quadrature), and map the scalar call
# otherwise (see `_batched_eval`). A vector observation on a modifier is
# per-point (the result is a vector), unlike the Product{Weighted}
# joint-scalar convention.
for f in (:pdf, :logpdf, :cdf, :logcdf, :ccdf, :logccdf)
    @eval function Distributions.$f(d::Transformed, x::AbstractVector{<:Real})
        return _batched_eval(Distributions.$f, d.dist, x)
    end
end

Distributions.insupport(d::Transformed, x::Real) = _insupport(d.dist, x)

# The forward op doesn't change the sample type. Without this, batch sampling
# `rand(rng, d, n)` allocates a Vector{Any} (the Sampleable fallback) and
# errors inside Distributions' `_rand!`.
Base.eltype(::Type{<:Transformed{D}}) where {D} = _dist_eltype(D)

Base.rand(rng::AbstractRNG, d::Transformed) = rand(rng, d.dist)

# The forward op never touches sampling, so batch sampling can use the inner
# distribution's specialised sampler directly when available, and fall back to
# sampling `d` directly for duck-typed bases with no `Distributions.sampler`.
sampler(d::Transformed{<:Distributions.Sampleable}) = sampler(d.dist)
sampler(d::Transformed) = d

Distributions.params(d::Transformed) = (params(d.dist)..., _op_params(d.op)...)

# The forward op the convolution layer applies.

# Peel forward-transform wrappers to the underlying distribution, returning
# `(dist, ops)` where `ops` is the ordered tuple of ops to apply to a series. A
# non-transform leaf has no ops.
_peel_forward(d) = (d, ())
function _peel_forward(d::Transformed)
    inner, ops = _peel_forward(d.dist)
    return inner, (ops..., d.op)
end

# Apply a tuple of forward ops to a series, in order.
function _apply_forward_ops(series, ops)
    return foldl((s, op) -> _apply_op(op, s), ops; init = series)
end

# ============================================================================
# Declared and effective intensity (#106)
# ============================================================================
#
# A `thin(d, p)` node's factor `p` already reads through `get_factor(get_op(d))`
# (#61); `intensity` is a plain reader of the same declared factor under its
# own name, so "declared" is a first-class idea distinguishable from the
# derived `effective_intensity` below. Reuses the existing `ThinOp` factor
# rather than adding a second, parallel intensity concept on tree nodes.

@doc "

Return the declared intensity (expected-count factor) a [`thin`](@ref) node
carries.

The same factor [`get_factor`](@ref)`(`[`get_op`](@ref)`(d))` reads, under a
name of its own so \"declared\" is a first-class idea, distinguishable from
[`effective_intensity`](@ref)'s derived quantity. Errors clearly for any node
with no declared factor (a plain distribution, or a [`Transformed`](@ref)
carrying a [`CumulativeOp`](@ref) or a bare callable op).

# Arguments
- `d`: a [`thin`](@ref) node (a [`Transformed`](@ref) carrying a
  [`ThinOp`](@ref)).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

node = thin(Gamma(2.0, 1.0), 0.3)
intensity(node)

# output

0.3
```

# See also
- [`effective_intensity`](@ref): the same factor scaled by tree context.
"
intensity(d::Transformed) = _node_intensity(get_op(d))
_node_intensity(op::ThinOp) = get_factor(op)
_node_intensity(op) = _no_intensity_error()

intensity(d) = _no_intensity_error()

function _no_intensity_error()
    throw(
        ArgumentError(
            "no declared intensity: only a `thin(d, p)` node (a `Transformed` " *
                "carrying a `ThinOp`) has a declared factor"
        )
    )
end

@doc "

Return the effective intensity of a declared factor within a composed tree.

The node at `path`'s declared [`intensity`](@ref), scaled by the probability
its active period is reached and by the fraction of its kernel mass
surviving the competing components above it in the tree. Equivalent to
hand-integrating the component-resolved sub-density, but read straight off
the tree. Needs ComposedDistributions.jl loaded to descend a non-empty
`path`; an empty `path` reads `tree` itself, needing no tree machinery.

A `Resolve`/`Compete` ancestor discounts the reach by its branch
probability. A `Sequential`/`Parallel`/`Choose` ancestor passes straight
through with no discount. Every `Sequential`/`Parallel` child always
executes, and a `Choose` alternative is picked by the data rather than a
modelled probability. Do not sum `effective_intensity` across a `Choose`
node's alternatives to get a combined intensity: only one alternative
applies per record, so a caller summing over them double-counts.

# Arguments
- `tree`: the composed tree (or a bare node) to read.
- `path`: a tuple of edge names, the same form [`update`](@ref)/
  [`prune`](@ref)/[`splice`](@ref) accept, from `tree` down to the node whose
  factor to read.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

node = thin(Gamma(2.0, 1.0), 0.3)
effective_intensity(node, ())

# output

0.3
```

# See also
- [`intensity`](@ref): the plain declared-factor reader (no tree context).
"
function effective_intensity(tree, path::Tuple)
    isempty(path) && return intensity(tree)
    throw(
        ArgumentError(
            "effective_intensity(tree, path) with a non-empty path needs a " *
                "composed tree to descend; load ComposedDistributions.jl (`using " *
                "ComposedDistributions`), which teaches this function to walk a " *
                "Sequential/Parallel/Resolve/Compete/Choose tree"
        )
    )
end

# --- Thin-factor peeling ---------------------------------------------------

@doc "

The `thin` factors of a distribution, outermost first, as a tuple.

Every `thin` layer reachable through nested wrappers (`affine`, `weight`,
`modify`, `thin`) contributes one factor, so a `thin` buried under another
wrapper is not lost.
A distribution with no `thin` layer gives the empty tuple.
This is the one accessor that the thin product (`prod(thin_factors(d))`) and
the parameter-table rows of nested thin layers are derived from.

# Arguments
- `d`: a (possibly wrapped) distribution.

# Examples
```jldoctest
using ModifiedDistributions, Distributions
using ModifiedDistributions: thin_factors

thin_factors(thin(thin(Gamma(2.0, 1.0), 0.4), 0.7))

# output

(0.7, 0.4)
```

See also: [`thin`](@ref)
"
thin_factors(d::Transformed) = (_op_thin_factors(get_op(d))..., thin_factors(get_dist(d))...)
thin_factors(d::Union{Affine, Weighted}) = thin_factors(get_dist(d))
thin_factors(d) = ()

_op_thin_factors(op::ThinOp) = (get_factor(op),)
_op_thin_factors(op) = ()

# The product of every `thin` factor; a leaf with no `thin` contributes the
# multiplicative identity.
_thin_factor(d) = prod(thin_factors(d); init = 1.0)
