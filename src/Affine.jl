@doc """

The distribution of a deterministic affine transform `Y = scale * X + shift`
of an inner distribution `X`, with `scale > 0` and any real `shift`.

For a continuous inner distribution, computed by the change-of-variables for a
strictly increasing affine map: with `x = (y - shift) / scale`,

```math
f_Y(y) = f_X\\!\\left(\\frac{y - \\text{shift}}{\\text{scale}}\\right)
         \\frac{1}{\\text{scale}}, \\qquad
F_Y(y) = F_X\\!\\left(\\frac{y - \\text{shift}}{\\text{scale}}\\right).
```

For an inner distribution on a lattice (a discrete or interval-censored one),
the probability mass moves to the rescaled lattice without the Jacobian term: `P(Y = y) = P(X = (y - shift) / scale)`.

`Affine` is a `UnivariateDistribution` with the value support of the inner
distribution, so it works anywhere a distribution is expected.

# See also
- [`affine`](@ref): constructor function
"""
struct Affine{D, T <: Real, S <: ValueSupport} <:
    AbstractModifiedDistribution{Univariate, S}
    "The inner distribution being transformed."
    dist::D
    "The positive multiplicative scale."
    scale::T
    "The additive shift."
    shift::T

    function Affine(dist::D, scale::T, shift::T) where {D, T <: Real}
        _check_base_dist(dist)
        _check_unweighted(dist)
        scale > zero(scale) ||
            throw(ArgumentError("scale must be positive; got $(scale)"))
        return new{D, T, _value_support(D)}(dist, scale, shift)
    end
end

@doc "

Create an affine-transformed distribution `Y = scale * X + shift`.

For a distribution with a point mass, such as a `censored` one, use this and not
`scale * d + shift`, whose density is wrong at the point.

# Arguments
- `dist`: the inner distribution `X`.

# Keyword Arguments
- `scale`: positive multiplicative factor (default `1`).
- `shift`: additive offset (default `0`).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = affine(LogNormal(1.5, 0.5); scale = 2.0, shift = 1.0)
round(logpdf(d, 5.0); digits = 4)

# output

-2.9141
```

# See also
- [`Affine`](@ref): the wrapped type
"
@inline function affine(dist; scale::Real = 1, shift::Real = 0)
    # Inlined because Enzyme forward gives a wrong gradient, with no error, when
    # an untyped global goes by keyword into a call that is not. The same goes
    # for each `@inline` on a function with keywords.
    s, h = promote(float(scale), float(shift))
    return Affine(dist, s, h)
end

# Map an observed `y` back to the inner variate `x = (y - shift) / scale`. For
# an inner law on a grid or with a point mass, a point that rounding put next to
# one of those points is that point. A step of 8 `eps` below a point is not
# rounding: `_just_before` and ComposableRecurrences take one to ask for what
# comes before the point.
function _affine_inv(d::Affine, y::Real)
    x = (y - d.shift) / d.scale
    places = _point_places(d.dist)
    lattice = _is_lattice(d.dist)
    lattice || !isempty(places) || return x
    size_y = abs(primal(y)) + abs(primal(d.shift))
    slack = 3 * eps(float(size_y)) / primal(d.scale)
    lattice && return _snap(d.dist, x, slack)
    for at in places
        abs(primal(x) - primal(at)) <= slack && return oftype(x, at)
    end
    return x
end

# Parameter extraction: inner params followed by the affine pair.
params(d::Affine) = (params(d.dist)..., d.scale, d.shift)

_own_partype(::Affine{D, T}) where {D, T} = T

function Base.eltype(::Type{<:Affine{D, T}}) where {D, T}
    return promote_type(_dist_eltype(D), T)
end

# An unbounded inner support stays unbounded under the affine map. The
# product `scale * Inf` is not formed in that case: a reverse-mode backend
# records it on its tape even when only its type is used, and its `Inf` partial
# then turns the zero adjoint into a `NaN` gradient for the scale.
function _affine_bound(d::Affine, m)
    T = float(promote_type(typeof(d.scale), typeof(d.shift), typeof(m)))
    return isinf(m) ? T(m) : d.scale * m + d.shift
end

minimum(d::Affine) = _affine_bound(d, minimum(d.dist))

maximum(d::Affine) = _affine_bound(d, maximum(d.dist))

insupport(d::Affine, y::Real) = _insupport(d.dist, _affine_inv(d, y))

@doc "

Compute the probability density function.

See also: [`logpdf`](@ref)
"
pdf(d::Affine, y::Real) = exp(logpdf(d, y))

@doc "

Compute the log probability density function via change of variables. For a
continuous inner distribution this includes the log-Jacobian `-log(scale)`. For
an inner law on a lattice the mass moves without it, and a point off the
rescaled lattice has no mass.

See also: [`pdf`](@ref), [`cdf`](@ref)
"
function logpdf(d::Affine, y::Real)
    x = _affine_inv(d, y)
    return _affine_logpdf(d, x, _ask(logpdf_ad_safe, d.dist, x))
end

# The log density at the inner point `x`, given the inner log density there. An
# interval-censored law reads a value inside a bin as that bin, so the lattice
# is checked here rather than left to the inner law.
function _affine_logpdf(d::Affine, x, lp)
    _is_point_mass(d.dist, x) && return lp
    _is_lattice(d.dist) || return lp - log(d.scale)
    return _on_support_points(d.dist, x) ? lp : oftype(lp, -Inf)
end

@doc "

Compute the cumulative distribution function.

See also: [`logcdf`](@ref), [`quantile`](@ref)
"
cdf(d::Affine, y::Real) = cdf_ad_safe(d.dist, _affine_inv(d, y))

@doc "

Compute the log cumulative distribution function.

See also: [`cdf`](@ref)
"
logcdf(d::Affine, y::Real) = logcdf_ad_safe(d.dist, _affine_inv(d, y))

@doc "

Compute the complementary cumulative distribution function via change of
variables (avoids the `1 - cdf` fallback, keeping precision in the upper tail).

See also: [`cdf`](@ref), [`logccdf`](@ref)
"
ccdf(d::Affine, y::Real) = ccdf_ad_safe(d.dist, _affine_inv(d, y))

@doc "

Compute the log complementary cumulative distribution function.

See also: [`ccdf`](@ref)
"
logccdf(d::Affine, y::Real) = logccdf_ad_safe(d.dist, _affine_inv(d, y))

# Batched observations. A vector observation on a modifier is per-point (the
# result is a vector), unlike the Product{Weighted} joint-scalar convention.
# The whole batch is transformed and handed to `_batched_eval`, which makes
# one inner call when the inner distribution declares a specialised batched
# method (e.g. a convolved distribution's single-solve quadrature) and a
# per-point scalar map otherwise.

@doc "

Compute the log probability density for a vector of observations, per point.

The whole transformed batch reaches the inner distribution in one call when
it provides a batched `logpdf`. A vector observation on a modifier is per-point
(a vector result), unlike the `Product{<:Weighted}` joint-scalar convention.

See also: [`pdf`](@ref)
"
function logpdf(d::Affine, y::AbstractVector{<:Real})
    x = _affine_inv.(Ref(d), y)
    lps = _batched_eval(logpdf, d.dist, x, logpdf_ad_safe)
    return _affine_logpdf.(Ref(d), x, lps)
end

@doc "

Compute the probability density for a vector of observations, per point
(one batched inner call through the vector [`logpdf`](@ref)).

See also: [`logpdf`](@ref)
"
pdf(d::Affine, y::AbstractVector{<:Real}) = exp.(logpdf(d, y))

@doc "

Compute the cumulative distribution function for a vector of observations,
per point (a single batched inner call when available).

See also: [`cdf`](@ref)
"
function cdf(d::Affine, y::AbstractVector{<:Real})
    return _batched_eval(cdf, d.dist, _affine_inv.(Ref(d), y))
end

@doc "

Compute the log cumulative distribution function for a vector of
observations, per point (a single batched inner call when available).

See also: [`logcdf`](@ref)
"
function logcdf(d::Affine, y::AbstractVector{<:Real})
    return _batched_eval(logcdf, d.dist, _affine_inv.(Ref(d), y))
end

@doc "

Compute the complementary cumulative distribution function for a vector of
observations, per point (a single batched inner call when available).

See also: [`ccdf`](@ref)
"
function ccdf(d::Affine, y::AbstractVector{<:Real})
    return _batched_eval(ccdf, d.dist, _affine_inv.(Ref(d), y))
end

@doc "

Compute the log complementary cumulative distribution function for a vector
of observations, per point (a single batched inner call when available).

See also: [`logccdf`](@ref)
"
function logccdf(d::Affine, y::AbstractVector{<:Real})
    return _batched_eval(logccdf, d.dist, _affine_inv.(Ref(d), y))
end

@doc "

Compute the quantile function (inverse CDF).

See also: [`cdf`](@ref), `invlogccdf`
"
function quantile(d::Affine, p::Real)
    return d.scale * quantile_ad_safe(d.dist, p) + d.shift
end

@doc "

Compute the inverse log complementary cumulative distribution function.

See also: [`logccdf`](@ref), [`quantile`](@ref)
"
invlogccdf(d::Affine, lp::Real) = d.scale * _invlogccdf(d.dist, lp) + d.shift

@doc "

Generate a random sample by transforming an inner draw.

See also: [`quantile`](@ref)
"
function Base.rand(rng::AbstractRNG, d::Affine)
    return d.scale * rand(rng, d.dist) + d.shift
end

@doc "

Compute the mean via the affine transform of the inner mean.

See also: [`var`](@ref)
"
mean(d::Affine) = d.scale * mean(d.dist) + d.shift

@doc "

Compute the variance via the affine transform of the inner variance.

See also: [`mean`](@ref)
"
var(d::Affine) = d.scale^2 * var(d.dist)

# Remaining summary statistics via the affine identities. These functions are
# extended by qualified name (they are not imported at the top of the module).
Distributions.std(d::Affine) = d.scale * Distributions.std(d.dist)
function Distributions.median(d::Affine)
    return d.scale * Distributions.median(d.dist) + d.shift
end
Distributions.mode(d::Affine) = d.scale * Distributions.mode(d.dist) + d.shift
# Skewness and (excess) kurtosis are invariant under a positive affine map.
Distributions.skewness(d::Affine) = Distributions.skewness(d.dist)
Distributions.kurtosis(d::Affine) = Distributions.kurtosis(d.dist)
# Differential entropy picks up the log-Jacobian of the map; discrete entropy
# is invariant under a bijection.
function Distributions.entropy(d::Affine)
    inner = Distributions.entropy(d.dist)
    return _is_lattice(d.dist) ? inner : inner + log(d.scale)
end
