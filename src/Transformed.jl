# Forward-transform leaves: a generic transform with thin / cumulative.
#
# A forward transform carries a deterministic operation intended for the count
# series a downstream convolution layer produces. `series_transform` and
# `cumulative` are transparent: they delegate every distribution method to the
# inner distribution and materialise only when a series is passed through
# their op.
#
# `thin` is the exception. Thinning by `p` means the event is observed with
# probability `p`, so a thinned law is defective: it holds mass `p`, and its
# density, cdf and draws follow the defective-law convention (the cdf is `p`
# times the inner cdf and tops out at `p`, a draw is `missing` with probability
# `1 - p`). The factor also scales a downstream count series through the op.
#
# One node type, `Transformed`, carries an op. `thin` and `cumulative` are
# specialised constructors over it with typed ops (so the factor stays
# introspectable and validated); the generic `series_transform(d, f)` accepts
# any callable `series -> series` as an escape hatch.

# The ops.

@doc "

The forward op carried by [`thin`](@ref): multiply a downstream count
series by a fixed factor (thinning / rescaling of expected counts).
Read the factor through [`get_factor`](@ref) and [`thin_factors`](@ref).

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
downstream convolution layer produces. A generic or [`cumulative`](@ref) op is
transparent to every distribution method (they delegate to the inner
distribution). A [`thin`](@ref) op makes the law defective: it holds the
thinning probability as its total mass. Construct with the generic
[`series_transform`](@ref) or the specialised [`thin`](@ref) /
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

@doc raw"""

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
"""
series_transform(d, op) = Transformed(d, op)

@doc "

Thin a distribution by a probability `p`: the event occurs with probability `p`.

`thin(d, p)` carries a fixed factor `p ∈ [0, 1]` (e.g. ascertainment of cases,
the infection fatality ratio for deaths). The thinned law is defective, with
the standard convention for a law that holds less than unit mass:

- [`occurrence_probability`](@ref) is `p` times that of `d`, so `is_defective`
  is `true` for `p < 1`, and `cdf(d, Inf) == p`;
- `pdf` and `cdf` are `p` times those of `d`, and `logpdf` is
  `log(p) + logpdf(d)`;
- `rand` returns `missing` with probability `1 - p`, and a batch draw is then a
  `Vector{Union{Missing, Float64}}`;
- `quantile` and `invlogccdf` are undefined above the mass `p` and throw a
  `DomainError` there.

`censored(thin(d, p); upper)` records an event that never happens as the limit,
so its draws and quantiles are never missing.

The same factor scales a downstream count series (`gain = p` on `Convolution`
or `Recurrence` in
[ComposableRecurrences.jl](https://github.com/EpiAware/ComposableRecurrences.jl)),
so a kernel built from a thinned law sums to `p` times that of `d`.
To score a record with a weight and leave the law unchanged, use
[`weight`](@ref) instead.
A function `p` of the event time gives a [`TimeThinned`](@ref) law with density
`p(t) * pdf(d, t)`.

# Arguments
- `d`: the inner distribution.
- `p`: the thinning probability in ``[0, 1]``.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = thin(LogNormal(1.5, 0.5), 0.3)
(occurrence_probability(d), is_defective(d), cdf(d, Inf))

# output

(0.3, true, 0.3)
```

# See also
- [`series_transform`](@ref): the generic forward transform
- [`cumulative`](@ref): cumulative-sum a series
- [`weight`](@ref): score a record with a weight and leave the law unchanged
"
function thin(dist, p::Real)
    0 <= primal(p) <= 1 ||
        throw(ArgumentError("thin probability must be in [0, 1]; got $(p)"))
    return Transformed(dist, ThinOp(p))
end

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

for f in (:pdf, :logpdf)
    @eval function Distributions.$f(d::Transformed, x::Real)
        return _ask($(Symbol(f, :_ad_safe)), d.dist, x)
    end
end
Distributions.invlogccdf(d::Transformed, x::Real) = _invlogccdf(d.dist, x)
# The cdf family and the quantile go through the AD-safe hooks so a wrapped
# Gamma (or any base with AD-safe methods) differentiates on every backend.
Distributions.quantile(d::Transformed, p::Real) = quantile_ad_safe(d.dist, p)
for f in (:cdf, :logcdf, :ccdf, :logccdf)
    hook = Symbol(f, :_ad_safe)
    @eval Distributions.$f(d::Transformed, x::Real) = $hook(d.dist, x)
end

# A thinned law is defective: it holds the thinning probability as its total
# mass. The density and cdf scale by `p`, the survival is `1 - p F`, and the
# quantile is undefined above `p`.
const _Thinned = Transformed{<:Any, <:ThinOp}

_thin_prob(d::_Thinned) = d.op.factor

Distributions.pdf(d::_Thinned, x::Real) =
    _thin_prob(d) * _ask(pdf_ad_safe, d.dist, x)
function Distributions.logpdf(d::_Thinned, x::Real)
    return log(_thin_prob(d)) + _inner_logpdf(d.dist, x)
end
Distributions.cdf(d::_Thinned, x::Real) = _thin_prob(d) * cdf_ad_safe(d.dist, x)
function Distributions.logcdf(d::_Thinned, x::Real)
    return log(_thin_prob(d)) + logcdf_ad_safe(d.dist, x)
end
function Distributions.ccdf(d::_Thinned, x::Real)
    p = _thin_prob(d)
    return (one(p) - p) + p * ccdf_ad_safe(d.dist, x)
end
# A log survival of `-Inf` in the base has no derivative, so from the end of its
# support on the survival is summed before the log is taken.
function Distributions.logccdf(d::_Thinned, x::Real)
    return _replayed(_plain_logccdf, d, x)
end
function _plain_logccdf(d::_Thinned, x::Real)
    x >= maximum(d.dist) && return log(ccdf(d, x))
    p = _thin_prob(d)
    lccdf = logccdf_ad_safe(d.dist, x)
    iszero(primal(p)) && return log1p(p * expm1(lccdf))
    isone(primal(p)) && return _from_whole(lccdf, 1 - p)
    return logaddexp(log1p(-p), log(p) + lccdf)
end

# The general forms take the log of zero at a probability of 0 or 1, which has
# no derivative. This is `log(exp(l) + missed * (1 - exp(l)))` for a `missed` of
# zero, and keeps a small survival exact.
function _from_whole(l, missed)
    primal(l) > -700 || return l
    return l + log1p(missed * expm1(-l))
end

function Distributions.quantile(d::_Thinned, q::Real)
    p = _thin_prob(d)
    _check_quantile_arg(q)
    q <= p || throw(_thin_mass_error(q, p))
    return quantile_ad_safe(d.dist, p > zero(p) ? q / p : zero(q))
end

# Invert the log-survival `log(1 - p F)`: the survival never falls below
# `1 - p`, so a level at or below `log(1 - p)` is never reached.
function Distributions.invlogccdf(d::_Thinned, lp::Real)
    p = _thin_prob(d)
    isone(primal(p)) &&
        return _invlogccdf(d.dist, _from_whole(lp, 1 - inv(p)))
    lp <= log1p(-p) && throw(_thin_mass_error(lp, p))
    lq = lp + log1mexp(log1p(-p) - lp) - log(p)
    return _invlogccdf(d.dist, lq)
end

function _thin_mass_error(val, p)
    return DomainError(
        val,
        "the thinned law holds probability mass $(p), so this level is never " *
            "reached and the quantile is undefined."
    )
end

# The event occurs with probability `p`: otherwise the draw is `missing`.
function Base.rand(rng::AbstractRNG, d::_Thinned)
    return rand(rng) < _thin_prob(d) ? rand(rng, d.dist) : missing
end

# Batched observations scale the inner batch the same way.
Distributions.pdf(d::_Thinned, x::AbstractVector{<:Real}) =
    _thin_prob(d) .* _batched_eval(Distributions.pdf, d.dist, x)
Distributions.logpdf(d::_Thinned, x::AbstractVector{<:Real}) =
    log(_thin_prob(d)) .+ _batched_eval(Distributions.logpdf, d.dist, x)
Distributions.cdf(d::_Thinned, x::AbstractVector{<:Real}) =
    _thin_prob(d) .* _batched_eval(Distributions.cdf, d.dist, x)
Distributions.logcdf(d::_Thinned, x::AbstractVector{<:Real}) =
    log(_thin_prob(d)) .+ _batched_eval(Distributions.logcdf, d.dist, x)
function Distributions.ccdf(d::_Thinned, x::AbstractVector{<:Real})
    p = _thin_prob(d)
    return (one(p) - p) .+ p .* _batched_eval(Distributions.ccdf, d.dist, x)
end
function Distributions.logccdf(d::_Thinned, x::AbstractVector{<:Real})
    return _replayed(_plain_logccdfs, d, x)
end
function _plain_logccdfs(d::_Thinned, x::AbstractVector{<:Real})
    any(>=(maximum(d.dist)), x) && return log.(ccdf(d, x))
    p = _thin_prob(d)
    lccdf = _batched_eval(Distributions.logccdf, d.dist, x)
    iszero(primal(p)) && return log1p.(p .* expm1.(lccdf))
    isone(primal(p)) && return _from_whole.(lccdf, 1 - p)
    return logaddexp.(log1p(-p), log(p) .+ lccdf)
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
_own_partype(d::Transformed{<:Any, <:ThinOp}) = typeof(d.op.factor)

Base.eltype(::Type{<:Transformed{D}}) where {D} = _dist_eltype(D)

Base.rand(rng::AbstractRNG, d::Transformed) = rand(rng, d.dist)

# These ops never touch sampling, so batch sampling can use the inner
# distribution's specialised sampler directly when available, and fall back to
# sampling `d` directly for duck-typed bases with no `Distributions.sampler`.
sampler(d::Transformed{<:Distributions.Sampleable}) = sampler(d.dist)
sampler(d::Transformed) = d
# A thinned draw can be `missing`, which the inner sampler never returns.
sampler(d::Transformed{<:Distributions.Sampleable, <:ThinOp}) = d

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
# Declared and effective intensity
# ============================================================================
#
# A `thin(d, p)` node's declared factor is `get_factor(d)`; the tree walk below
# starts from it. A node with no declared factor errors clearly.
_declared_intensity(d::Transformed{<:Any, <:ThinOp}) = d.op.factor
_declared_intensity(d) = _no_intensity_error()

function _no_intensity_error()
    throw(
        ArgumentError(
            "no declared intensity: only a `thin(d, p)` node " *
                "(a `Transformed` carrying a thin factor) has a declared factor"
        )
    )
end

@doc raw"""

Return the effective intensity of a declared factor within a composed tree.

The node at `path`'s declared thin factor ([`get_factor`](@ref)), scaled by the probability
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
- `path`: a tuple of edge names, the same form `update`/
  `prune`/`splice` accept, from `tree` down to the node whose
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
- [`get_factor`](@ref): the plain declared factor (no tree context).
- [`thin_factors`](@ref): the thin factors of every layer.
"""
function effective_intensity(tree, path::Tuple)
    isempty(path) && return _declared_intensity(tree)
    throw(
        ArgumentError(
            "effective_intensity(tree, path) with a non-empty path needs a " *
                "composed tree to descend; load ComposedDistributions.jl " *
                "(`using ComposedDistributions`), which teaches this " *
                "function to walk a " *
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
function thin_factors(d::Transformed)
    return (_op_thin_factors(get_op(d))..., thin_factors(get_dist(d))...)
end
thin_factors(d::Union{Affine, Weighted}) = thin_factors(get_dist(d))
thin_factors(d) = ()

_op_thin_factors(op::ThinOp) = (op.factor,)
_op_thin_factors(op) = ()
