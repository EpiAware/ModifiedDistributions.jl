# Abstract type hierarchy: the single-base modifier leaves.
#
# The modifier family shares one supertype: concrete types subtype it, and
# shared behaviour and the documented interface hang off it.
#
# The abstract is parametric on variate form `F` (`Univariate` today) so it
# preserves `Distribution{F, S}` — and so the `UnivariateDistribution{S}`
# alias for the univariate members, leaving existing dispatch unchanged.

@doc """

Supertype of the wrappers that modify one inner distribution:
[`Affine`](@ref), [`Weighted`](@ref), [`Transformed`](@ref),
[`Modified`](@ref), [`Tilted`](@ref), [`TimeThinned`](@ref) and
[`ConditionedOn`](@ref).
It is parametric on variate form.

Required methods a concrete subtype implements (the leaf interface):

- an inner distribution, returned by [`get_dist`](@ref);
- the univariate interface (`pdf` / `logpdf` / `cdf` / `quantile` /
  `minimum` / `maximum` / `insupport` / `params`), forwarded or specialised;
- optionally `Base.show`; the default prints `Name(inner)`.

ComposedDistributions.jl peels a modifier leaf through `get_dist`.
Its `rewrap_leaf` verb and table hooks (`node_attributes` / `from_table`) are
not part of this package's contract.
Their methods for modifier leaves live in this package's own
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

# Distributions works out `scale * Inf + shift` for a law with no end, and its
# `Inf` partial gives the scale a `NaN` gradient under Mooncake reverse.
function _insupport(
        d::Distributions.AffineDistribution{<:Real, Continuous}, x::Real
    )
    lo, hi = minimum(d.ρ), maximum(d.ρ)
    from, to = d.σ < 0 ? (hi, lo) : (lo, hi)
    isnan(x) && return false
    return (isinf(from) || d.σ * from + d.μ <= x) &&
        (isinf(to) || x <= d.σ * to + d.μ)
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
    d isa Type && throw(
        ArgumentError(
            "give a distribution and not its type: `$(nameof(d))` needs its " *
                "parameters, as in `Gamma(2.0, 1.0)`"
        )
    )
    _scales_point_mass(d) && throw(
        ArgumentError(
            "scaling a law with a point mass by `*` or `/` gives it the " *
                "wrong probability there, so it cannot be modified; use " *
                "`affine(d; scale, shift)` in place of `scale * d + shift`"
        )
    )
    return nothing
end

# Distributions divides a point mass by the scale as if it were a density, and
# with a negative scale the `cdf` leaves it out.
_scales_point_mass(d) = false
_scales_point_mass(d::Distributions.Truncated) =
    _scales_point_mass(d.untruncated)
_scales_point_mass(d::Distributions.AffineDistribution) =
    _scales_point_mass(d.ρ) ||
    (primal(d.σ) != 1 && !isempty(_point_places(d.ρ)))

# A law holds its own copy of an array, and of the support and probabilities of
# a discrete base. A caller's constant array beside a fitted value breaks strict
# Enzyme activity analysis.
_own(x) = x
_own(x::AbstractArray) =
    isconcretetype(eltype(x)) ? copy(x) : _of_one_type(x)

# An array that can hold several types, such as a `Vector{Real}`, as one of the
# type that its values share. Enzyme takes the value of a constant in such an
# array for its derivative once the array is copied, with no error.
# One that could hold `missing` is neither copied nor converted: converting it
# is right for constants, and hides an error of Enzyme where one is fitted.
function _of_one_type(x::AbstractArray{T}) where {T}
    (isconcretetype(nonmissingtype(T)) || isempty(x)) && return x
    return convert(AbstractArray{mapreduce(typeof, promote_type, x)}, x)
end
function _own(d::Distributions.DiscreteNonParametric)
    return Distributions.DiscreteNonParametric(
        copy(Distributions.support(d)), copy(Distributions.probs(d));
        check_args = false
    )
end

# The verbs keep a weight on the outside (see `outer_weight.jl`), so only a
# direct call of a constructor gets here.
_check_unweighted(d) = d isa Weighted ? _throw_weighted_inside() : nothing
@noinline function _throw_weighted_inside()
    throw(
        ArgumentError(
            "a weighted distribution cannot go inside another distribution; " *
                "build that one first and weight the result"
        )
    )
end

# The number type of a wrapped law: that of the law inside and of what the
# wrapper adds. `Distributions.partype` is `Float64` by default, which cannot
# hold the derivatives of either.
function Distributions.partype(d::AbstractModifiedDistribution)
    return promote_type(safe_partype(get_dist(d)), _own_partype(d))
end

# The number type of the parameters a wrapper adds. `Union{}` promotes to the
# type of the law inside.
_own_partype(::AbstractModifiedDistribution) = Union{}

@doc "

Whether `f(dist, xs)` for a vector `xs` shares work between the points.

`has_batched_method(f, dist)` is `false` unless a law says otherwise.
A modifier then calls `f` once for each point.
A law that is integrated numerically can use one integral for a whole vector,
and a modifier around it passes the vector on.
Add a method for a law of your own that does this.

# Arguments
- `f`: `logpdf`, `pdf`, `cdf` or another function of a law and a point.
- `dist`: the law.

# Examples
```jldoctest
using ModifiedDistributions, Distributions
using ModifiedDistributions: has_batched_method

numeric = modify(Gamma(2.0, 1.0), t -> 0.1 * t)
has_batched_method(logpdf, Gamma(2.0, 1.0)), has_batched_method(logpdf, numeric)

# output

(false, true)
```
"
has_batched_method(f, dist) = false

# A `Convolved` provides specialised whole-batch `logpdf`, `pdf` and `cdf` (one
# quadrature solve for the batch), so a modifier wrapping one delegates vector
# observations in a single call rather than a scalar map. The remaining
# cdf-family functions have no batched `Convolved` methods, so they keep the
# default scalar-map path.
has_batched_method(::typeof(Distributions.logpdf), ::Convolved) = true
has_batched_method(::typeof(Distributions.pdf), ::Convolved) = true
has_batched_method(::typeof(Distributions.cdf), ::Convolved) = true

# Evaluate `f` over a whole batch through a wrapped distribution: one
# batched call when the distribution declares a specialised method,
# otherwise a per-point scalar map (never Distributions' deprecated array
# fallbacks). Both branches agree up to the inner distribution's own
# batched-versus-scalar evaluation tolerance (a numeric-quadrature inner
# may share one grid across a batch), and the branch is on the
# wrapped distribution's type, never on a sampled value, so it is AD-safe.
function _batched_eval(
        f, dist, xs::AbstractVector{<:Real}, point = _by_point(f, dist)
    )
    has_batched_method(f, dist) && return f(dist, xs)
    return _ask(_each_of(point), dist, xs)
end
_each_of(f::F) where {F} = (dist, xs) -> map(Base.Fix1(f, dist), xs)

# `f(dist, x)` for the law a wrapper holds. A law from another package can
# choose by value, such as whether `x` is in its support, and a compiled
# ReverseDiff tape would keep the choice. The laws here see to that themselves.
_ask(f::F, dist, x) where {F} = _replayed(f, dist, x)
_ask(f::F, dist::AbstractModifiedDistribution, x) where {F} = f(dist, x)
# A record is for a composed law.
_ask(f::F, dist, x::Union{NamedTuple, Tuple}) where {F} = f(dist, x)
function _ask(
        f::F, dist::AbstractModifiedDistribution, x::Union{NamedTuple, Tuple}
    ) where {F}
    return f(dist, x)
end

# The density of the law a wrapper holds. The stock one has a `NaN` derivative
# at the start of a shifted law, which the parameters can put on any point.
# `Affine` sees to its own start, and these are the laws Distributions shifts.
const _Shifted = Union{
    Distributions.AffineDistribution,
    Distributions.Truncated{<:Distributions.AffineDistribution},
}
_by_point(f, dist) = f
_by_point(::typeof(logpdf), ::_Shifted) = logpdf_ad_safe
_by_point(::typeof(pdf), ::_Shifted) = pdf_ad_safe
_inner_logpdf(dist, x) = _ask(_by_point(logpdf, dist), dist, x)
_inner_pdf(dist, x) = _ask(_by_point(pdf, dist), dist, x)
