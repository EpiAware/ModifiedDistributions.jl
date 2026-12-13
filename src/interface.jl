# Abstract type hierarchy: the single-base modifier leaves.
#
# The modifier family shares one supertype (concrete types subtype the
# abstract; shared behaviour and the documented interface contract hang off
# it), ported from CensoredDistributions' integration/composed-stack
# `src/interface.jl` so the planned migration of its modifier leaves here
# (CensoredDistributions#343) is a straight swap.
#
# The abstract is parametric on variate form `F` (`Univariate` today) so it
# preserves `Distribution{F, S}` — and so the `UnivariateDistribution{S}`
# alias for the univariate members, leaving existing dispatch unchanged.

@doc """

Supertype of the single-base modifier leaves that wrap one inner distribution
and modify it: [`Affine`](@ref), [`Weighted`](@ref), [`Transformed`](@ref),
[`Modified`](@ref). CensoredDistributions' `TimeChange` and `Shared` leaves
stay upstream until the migration (CensoredDistributions#343) lands.
Parametric on variate form for symmetry with the upstream hierarchy.

Required methods a concrete subtype implements (the leaf interface):

- an inner base reachable as `.dist` (the default `show` accessor; override
  `ModifiedDistributions._modified_inner` if stored elsewhere) and via
  [`get_dist`](@ref);
- the univariate interface (`pdf` / `logpdf` / `cdf` / `quantile` /
  `minimum` / `maximum` / `insupport` / `params`), forwarded or specialised;
- optionally `Base.show`; the default below prints `Name(inner)`.

The `inner_dist` / `rewrap_leaf` round-trip verbs (and the table hooks
`node_attributes` / `from_table`) are ComposedDistributions.jl's generics, so
they are not part of this package's contract. Their methods for modifier
leaves live in this package's own
`ModifiedDistributionsComposedDistributionsExt`, which loads automatically when
ComposedDistributions.jl is present.

Verify a subtype with
`ModifiedDistributions.TestUtils.test_modified_interface`.
"""
abstract type AbstractModifiedDistribution{
    F <: VariateForm,
    S <: ValueSupport,
} <: Distribution{F, S} end

# Support inference for wrapped leaves. `Sampleable` subtypes supply
# `Distributions.value_support(D)` directly (preserving non-integer discrete
# laws such as `DiscreteNonParametric{Float64}`); duck-typed leaves with no
# `Sampleable` supertype read their support from `Base.eltype`, reading
# `Integer` element types as `Discrete` and anything else (including `Any`) as
# `Continuous`. Dispatch ensures `S` folds at compile time inside each
# wrapper's inner constructor.
function _value_support(::Type{D}) where {D <: Distributions.Sampleable}
    return Distributions.value_support(D)
end
_value_support(::Type{D}) where {D} = _duck_value_support(Base.eltype(D))
_duck_value_support(::Type{<:Integer}) = Discrete
_duck_value_support(::Type) = Continuous

# Element type helper for duck-typed bases. A leaf omitting `Base.eltype`
# defaults to `Any`, which breaks `float(promote_type(..., Any))` and allocates
# `Vector{Any}` during batch sampling; map `Any` to `Float64` while keeping any
# declared element type (e.g. `Int`, `Float32`) intact.
_dist_eltype(::Type{D}) where {D} = _safe_eltype(Base.eltype(D))
_safe_eltype(::Type{Any}) = Float64
_safe_eltype(::Type{T}) where {T} = T

# Support-membership helper for duck-typed bases. `Distributions.insupport` has
# no generic fallback on arbitrary structs, so fall back to bounds (and integer
# grid check when discrete) when a duck leaf omits `insupport`.
_insupport(d::Distributions.Sampleable, x::Real) = insupport(d, x)
function _insupport(d, x::Real)
    applicable(insupport, d, x) && return insupport(d, x)
    _value_support(typeof(d)) === Discrete && !isinteger(x) && return false
    return minimum(d) <= x <= maximum(d)
end

# Reject non-distribution scalars and collections that implement enough of Base
# / Statistics (`minimum`, `maximum`, `eltype`) to construct silently and fail
# downstream.
function _check_base_dist(d)
    if d isa Number || d isa AbstractArray
        throw(
            ArgumentError(
                "base distribution cannot be a Number or AbstractArray: " *
                    "got $(typeof(d))"
            )
        )
    end
    return nothing
end

# The inner base a modifier wraps, used by the default `show`. Every current
# subtype stores it as `.dist`; a subtype that does not overrides this
# accessor.
_modified_inner(d::AbstractModifiedDistribution) = d.dist

# Default one-line show for a modifier leaf: `Name(inner)`. Concrete subtypes
# with their own `show` (`Modified`) override it; the transform leaves
# (`Affine`, `Transformed`, `Weighted`) use this and so no longer fall back
# to the bare Distributions default. More specific than the concrete
# subtypes' own `show` and than `Distributions`' `show(::IO, ::Distribution)`,
# so no ambiguity.
function Base.show(io::IO, d::AbstractModifiedDistribution)
    return print(io, nameof(typeof(d)), "(", _modified_inner(d), ")")
end

# Batched observation plumbing shared by the modifier leaves.
#
# Whether `dist` provides a specialised batched method
# `f(dist, ::AbstractVector{<:Real})` worth a single vectorised call. No
# plain distribution does (Distributions' array evaluations are deprecated
# per-point maps); a downstream package adds hooks for a type that caches
# shared work across a batch of observations, e.g. a convolved
# distribution's single-solve batched quadrature. The `logpdf` case defers
# to `_has_batched_method` (the single batched-evaluation trait; the
# legacy `_has_batched_logpdf` in Weighted.jl aliases it), which a package
# already opts into for the Product{Weighted} fast path.
_has_batched_method(f, dist) = false

# A `Convolved` provides specialised whole-batch `logpdf`, `pdf` and `cdf` (one
# quadrature solve for the batch), so a modifier wrapping one delegates vector
# observations in a single call rather than a scalar map. The remaining
# cdf-family functions have no batched `Convolved` methods, so they keep the
# default scalar-map path.
_has_batched_method(::typeof(Distributions.logpdf), ::Convolved) = true
_has_batched_method(::typeof(Distributions.pdf), ::Convolved) = true
_has_batched_method(::typeof(Distributions.cdf), ::Convolved) = true

# Evaluate `f` over a whole batch through a wrapped distribution: one
# batched call when the distribution declares a specialised method,
# otherwise a per-point scalar map (never Distributions' deprecated array
# fallbacks). Both branches agree up to the inner distribution's own
# batched-versus-scalar evaluation tolerance (a numeric-quadrature inner
# may share one grid across a batch), and the branch is on the
# wrapped distribution's type, never on a sampled value, so it is AD-safe.
function _batched_eval(f, dist, xs::AbstractVector{<:Real})
    _has_batched_method(f, dist) || return map(Base.Fix1(f, dist), xs)
    return f(dist, xs)
end
