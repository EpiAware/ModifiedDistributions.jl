# Thinning that depends on the event time: the event is observed with
# probability `p(t)` when it falls at `t`, so the density is `p(t) * pdf(d, t)`
# and the law is defective, with mass `integral of p(t) pdf(d, t) dt`. Test
# sensitivity over the course of an infection is the standard case.

@doc raw"

A distribution thinned by a probability that depends on the event time: the
event at `t` is observed with probability `p(t)`, so the density is
`p(t) * pdf(dist, t)`.

Construct it with [`thin`](@ref)`(dist, p)` for a function `p`.
The law is defective, with the convention of a fixed [`thin`](@ref):

- [`occurrence_probability`](@ref) is the integral of `p(t) * pdf(dist, t)`;
- `cdf(d, Inf)` is that mass;
- `rand` returns `missing` when the event is not observed, so a batch draw is a
  `Vector{Union{Missing, Float64}}`;
- `quantile` and `invlogccdf` are undefined above the mass and throw a
  `DomainError`.

The mass and the `cdf` are numeric integrals.
`p` must return a value in ``[0, 1]``; a value outside it throws a
`DomainError` where it is evaluated.
A function carries no parameters, so only the base parameters join `params()`.

# Fields
- `dist`: the base distribution.
- `prob`: the detection probability as a function of the event time.
- `mass`: the occurrence probability, computed once at construction.

See also: [`thin`](@ref), [`occurrence_probability`](@ref)
"
struct TimeThinned{D, F, M <: Real} <:
    AbstractModifiedDistribution{Univariate, Continuous}
    "The base distribution."
    dist::D
    "The detection probability as a function of the event time."
    prob::F
    "The occurrence probability: the integral of `prob(t) * pdf(dist, t)`."
    mass::M

    function TimeThinned(dist::D, prob::F) where {D, F}
        _check_base_dist(dist)
        _check_unweighted(dist)
        _value_support(D) === Continuous || throw(
            ArgumentError(
                "a time-varying thin is defined for a continuous " *
                    "distribution; got $(nameof(D)) with value support " *
                    "$(_value_support(D))"
            )
        )
        mass = _by_segment(_plain_mass, new{D, F, Float64}(dist, prob, 1.0))
        return new{D, F, typeof(mass)}(dist, prob, mass)
    end

    # With the mass known, and the rest checked before.
    function TimeThinned(dist::D, prob::F, mass::M) where {D, F, M <: Real}
        return new{D, F, M}(dist, prob, mass)
    end
end

@doc "

Thin a distribution by a detection probability that depends on the event time.

`thin(d, p)` with a function `p` gives a defective law with density
`p(t) * pdf(d, t)`; see [`TimeThinned`](@ref).
The probability must stay in ``[0, 1]``.
It is integrated numerically, which is accurate for a function that is smooth
over the spread of `d`.
For a probability that jumps or holds for a short window, use
`thin(d, breaks, probabilities)`, which is exact.

# Arguments
- `d`: a continuous distribution.
- `p`: a function of the event time returning a probability in ``[0, 1]``.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = thin(Exponential(2.0), t -> 0.5)
round(occurrence_probability(d); digits = 6)

# output

0.5
```
"
thin(dist, p::Function) = TimeThinned(dist, p)

_plain_mass(d::TimeThinned) = _numeric_timethin_mass(d.dist, d.prob)

# The detection probability at `t`, checked to be a probability.
function _checked_prob(prob, t)
    p = prob(t)
    0 <= primal(p) <= 1 || throw(
        DomainError(
            t,
            "the detection probability must lie in [0, 1], but p($(t)) = $(p)",
        )
    )
    return p
end

# The mass holds the number type of the detection probability.
_own_partype(::TimeThinned{D, F, M}) where {D, F, M} = M

Base.eltype(::Type{<:TimeThinned{D, F, M}}) where {D, F, M} = float(
    promote_type(_dist_eltype(D), M)
)
minimum(d::TimeThinned) = minimum(d.dist)
maximum(d::TimeThinned) = maximum(d.dist)
insupport(d::TimeThinned, x::Real) = _insupport(d.dist, x)
params(d::TimeThinned) = params(d.dist)

@doc "

Compute the log probability density, `log(p(x)) + logpdf(dist, x)`.

See also: [`pdf`](@ref)
"
logpdf(d::TimeThinned, x::Real) = _by_support(_plain_logpdf, d, x)

function _plain_logpdf(d::TimeThinned, x::Real)
    insupport(d, x) || return oftype(float(logpdf_ad_safe(d.dist, x)), -Inf)
    return log(_checked_prob(d.prob, x)) + logpdf_ad_safe(d.dist, x)
end

@doc "

Compute the probability density function.

See also: [`logpdf`](@ref)
"
pdf(d::TimeThinned, x::Real) = _by_support(_plain_pdf, d, x)

# A product and not the exponential of `logpdf`, which has no derivative where a
# fitted probability is zero.
function _plain_pdf(d::TimeThinned, x::Real)
    insupport(d, x) || return zero(float(pdf_ad_safe(d.dist, x)))
    return _checked_prob(d.prob, x) * pdf_ad_safe(d.dist, x)
end

@doc "

Compute the cumulative distribution function by numeric integration.
It reaches the mass, not one, as `x` grows.

See also: [`quantile`](@ref)
"
cdf(d::TimeThinned, x::Real) = _by_segment(_plain_cdf, d, x)

function _plain_cdf(d::TimeThinned, x::Real)
    _before_start(d.dist, x, minimum(d)) && return zero(float(x) * d.mass)
    x == minimum(d) && return pdf(d, x)
    x >= maximum(d) && return d.mass + zero(float(x))
    return _numeric_timethin_cdf(d, x)
end

@doc "

Compute the log cumulative distribution function.

See also: [`cdf`](@ref)
"
logcdf(d::TimeThinned, x::Real) = log(cdf(d, x))

@doc "

Compute the complementary cumulative distribution function: the mass of the
event not being observed plus the observed mass after `x`, the latter
integrated over the upper tail.

See also: [`cdf`](@ref)
"
ccdf(d::TimeThinned, x::Real) = _by_segment(_plain_ccdf, d, x)

function _plain_ccdf(d::TimeThinned, x::Real)
    _before_start(d.dist, x, minimum(d)) && return one(float(x) * d.mass)
    x == minimum(d) && return 1 - pdf(d, x)
    x >= maximum(d) && return 1 - d.mass + zero(float(x))
    return _numeric_timethin_ccdf(d, x)
end

@doc "

Compute the log complementary cumulative distribution function.

See also: [`ccdf`](@ref)
"
logccdf(d::TimeThinned, x::Real) = log(ccdf(d, x))

@doc "

Compute the quantile by inverting the numeric `cdf`. A level above the
occurrence probability has no quantile and throws a `DomainError`.

See also: [`cdf`](@ref)
"
function quantile(d::TimeThinned, p::Real)
    return _replayed(_plain_quantile, d, p)
end

function _plain_quantile(d::TimeThinned, p::Real)
    p <= d.mass || throw(
        DomainError(
            p,
            "the time-thinned law holds mass $(d.mass), so the " *
                "$(p)-quantile is undefined"
        )
    )
    return _bracketed_quantile(d, p)
end

@doc "

Compute the inverse log complementary cumulative distribution function.

See also: [`quantile`](@ref), [`logccdf`](@ref)
"
invlogccdf(d::TimeThinned, lp::Real) = quantile(d, -expm1(lp))

# An event at `t` is observed with probability `p(t)`: draw from the base and
# keep the draw with that probability.
function Base.rand(rng::AbstractRNG, d::TimeThinned)
    t = rand(rng, d.dist)
    ismissing(t) && return missing
    return rand(rng) < _checked_prob(d.prob, t) ? t : missing
end

function Base.rand(rng::AbstractRNG, d::TimeThinned, n::Int)
    xs = [rand(rng, d) for _ in 1:n]
    return any(ismissing, xs) ? xs : identity.(xs)
end

occurrence_probability(d::TimeThinned) = d.mass
_may_not_occur(::Type{<:TimeThinned}) = true

get_dist(d::TimeThinned) = d.dist
