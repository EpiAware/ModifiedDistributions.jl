# Exponential tilting of a univariate continuous law: the density is
# proportional to `pdf(d, t) * exp(rate * t)`, so a positive rate favours later
# times and a negative rate earlier ones. Forward and backward generation times
# during growth at rate `r` are the tilts by `+r` and `-r`.

@doc raw"

An exponentially tilted continuous distribution, with density
`pdf(dist, t) * exp(rate * t) / M`, where `M = E[exp(rate * T)]` is the moment
generating function of `dist` at `rate`.

Construct it with [`tilt`](@ref), which returns the closed-form law for a
`Gamma`, `Exponential` or `Normal` base and a `Tilted` for any other
continuous base.
The normalising constant uses the base's `mgf` where `Distributions` defines
one, and a numeric integral otherwise.
The tilted law is proper, even when the base is defective.

The `cdf` is a numeric integral of the tilted density, and the
`quantile` inverts it.
The `ccdf` integrates the upper tail directly, so it keeps its relative
precision far into the tail.

# Fields
- `dist`: the base distribution.
- `rate`: the tilt `rate`.
- `logmgf`: `log(M)`, computed once at construction.

See also: [`tilt`](@ref)
"
struct Tilted{D, T <: Real, L <: Real} <:
    AbstractModifiedDistribution{Univariate, Continuous}
    "The base distribution."
    dist::D
    "The tilt: the density is scaled by `exp(rate * t)`."
    rate::T
    "The log of the normalising constant `E[exp(rate * T)]`."
    logmgf::L

    function Tilted(dist::D, rate::T) where {D, T <: Real}
        _check_base_dist(dist)
        _check_unweighted(dist)
        _value_support(D) === Continuous || throw(
            ArgumentError(
                "tilt is defined for a continuous distribution; got " *
                    "$(nameof(D)) with value support $(_value_support(D))"
            )
        )
        logmgf = _tilt_logmgf(dist, rate)
        return new{D, T, typeof(logmgf)}(dist, rate, logmgf)
    end

    # With the normaliser known, and the rest checked before.
    function Tilted(dist::D, rate::T, logmgf::L) where {D, T <: Real, L <: Real}
        return new{D, T, L}(dist, rate, logmgf)
    end
end

@doc raw"

Tilt a continuous distribution exponentially: the density is proportional to
`pdf(d, t) * exp(rate * t)`.

A negative rate shifts mass to earlier times, a positive rate to later ones.
`Gamma`, `Exponential` and `Normal` bases stay in their own family:
`tilt(Gamma(a, θ), r)` is `Gamma(a, θ / (1 - r θ))`.
Other continuous bases return a [`Tilted`](@ref), with the normalising
constant from the base's moment generating function or, where it has none, a
numeric integral.
A rate at which the moment generating function is not finite throws a
`DomainError`.
For a tail heavier than exponential, such as that of a `LogNormal`, that is
every positive rate, so truncate such a base before tilting it upwards.
Tilting a tilted distribution adds the two rates.

The `cdf` of the `Gamma` this returns has no derivative in its parameters, as
for any `Gamma` in Distributions, so take gradients through
`EpiAwareADTools.cdf_ad_safe(d, x)`. The `logpdf` and the other tilted laws need
nothing special.

# Arguments
- `dist`: a continuous distribution.
- `rate`: the tilt; the density is scaled by `exp(rate * t)`.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = tilt(Gamma(2.5, 2.0), -0.15)
(shape(d), round(scale(d); digits = 4))

# output

(2.5, 1.5385)
```

See also: [`Tilted`](@ref)
"
tilt(dist, rate::Real) = Tilted(dist, rate)

function tilt(d::Gamma, rate::Real)
    θ = Distributions.scale(d)
    _check_tilt_rate(rate, 1 - rate * θ, "1 / scale = $(inv(θ))")
    return Gamma(Distributions.shape(d), θ / (1 - rate * θ))
end

function tilt(d::Exponential, rate::Real)
    θ = Distributions.scale(d)
    _check_tilt_rate(rate, 1 - rate * θ, "1 / scale = $(inv(θ))")
    return Exponential(θ / (1 - rate * θ))
end

tilt(d::Normal, rate::Real) = Normal(d.μ + rate * d.σ^2, d.σ)

# Tilts add up, so only their sum has to give a finite normaliser.
tilt(d::Tilted, rate::Real) = tilt(get_dist(d), get_rate(d) + rate)

function _check_tilt_rate(rate, margin, bound)
    margin > 0 || throw(
        DomainError(
            rate,
            "the moment generating function is finite only for a rate " *
                "below $(bound)",
        )
    )
    return nothing
end

# The log of the normalising constant: from the base's own moment generating
# function where it defines one, and from a numeric integral otherwise.
function _tilt_logmgf(dist, rate)
    logmgf = _replayed(_log_mgf, dist, rate)
    isfinite(logmgf) || throw(
        DomainError(
            rate,
            "the tilted law needs a finite moment generating function at the " *
                "rate, but log(E[exp(rate * T)]) = $(logmgf)"
        )
    )
    return logmgf
end

function _log_mgf(dist::Distributions.UnivariateDistribution, rate)
    return if hasmethod(Distributions.mgf, Tuple{typeof(dist), typeof(rate)})
        log(Distributions.mgf(dist, rate))
    else
        _numeric_log_mgf(dist, rate)
    end
end
_log_mgf(dist, rate) = _numeric_log_mgf(dist, rate)

# `Distributions.mgf` of a shifted or scaled law calls that of the law inside,
# which need not have one.
_log_mgf(dist::Distributions.AffineDistribution, rate) =
    rate * dist.μ + _log_mgf(dist.ρ, dist.σ * rate)

# The sum over the parts, scaled by its largest term so that it cannot overflow.
function _log_mgf(dist::Distributions.UnivariateMixture, rate)
    weights = Distributions.probs(dist)
    logs = [_log_mgf(part, rate) for part in Distributions.components(dist)]
    top = maximum(primal, logs)
    isfinite(top) || return oftype(first(logs), top)
    return top + log(sum(weights .* exp.(logs .- top)))
end

# `Distributions.mgf` gives a number, and no error, at a rate where the integral
# has no finite value.
_log_mgf(dist::Gamma, rate) =
    _gamma_log_mgf(Distributions.shape(dist), Distributions.scale(dist), rate)
_log_mgf(dist::Exponential, rate) =
    _gamma_log_mgf(1, Distributions.scale(dist), rate)
function _gamma_log_mgf(shape, scale, rate)
    left = 1 - rate * scale
    return left > 0 ? -shape * log(left) : oftype(float(shape * left), Inf)
end

# `Distributions.mgf` of a `Uniform` is taken about zero, so it overflows for a
# window far from zero and has no gradient at a rate of zero.
function _log_mgf(dist::Distributions.Uniform, rate)
    a, b = minimum(dist), maximum(dist)
    return rate * a + _log_exprel(rate * (b - a))
end

# `log((exp(x) - 1) / x)`, by its series near zero.
function _log_exprel(x)
    abs(x) < 0.01 && return x / 2 + x^2 / 24 - x^4 / 2880
    return x > 0 ? x + log(-expm1(-x) / x) : log(expm1(x) / x)
end

# Distributions.jl interface.

_own_partype(::Tilted{D, T, L}) where {D, T, L} = promote_type(T, L)

Base.eltype(::Type{<:Tilted{D, T, L}}) where {D, T, L} = float(
    promote_type(_dist_eltype(D), T, L)
)
minimum(d::Tilted) = minimum(d.dist)
maximum(d::Tilted) = maximum(d.dist)
insupport(d::Tilted, x::Real) = _insupport(d.dist, x)
params(d::Tilted) = (params(d.dist)..., d.rate)

@doc "

Compute the log probability density, `logpdf(dist, x) + rate * x - logmgf`.

See also: [`pdf`](@ref)
"
logpdf(d::Tilted, x::Real) = _by_support(_plain_logpdf, d, x)

function _plain_logpdf(d::Tilted, x::Real)
    lp = logpdf_ad_safe(d.dist, x) + d.rate * x - d.logmgf
    return insupport(d, x) ? lp : oftype(lp, -Inf)
end

@doc "

Compute the probability density function.

See also: [`logpdf`](@ref)
"
pdf(d::Tilted, x::Real) = exp(logpdf(d, x))

@doc "

Compute the cumulative distribution function by numeric integration of the
tilted density.

See also: [`quantile`](@ref)
"
cdf(d::Tilted, x::Real) = _replayed(_plain_cdf, d, x)

function _plain_cdf(d::Tilted, x::Real)
    _before_start(d.dist, x, minimum(d)) &&
        return zero(float(x) * d.rate * exp(d.logmgf))
    x >= maximum(d) && return one(float(x) * d.rate * exp(d.logmgf))
    return _numeric_tilt_cdf(d, x)
end

@doc "

Compute the log cumulative distribution function.

See also: [`cdf`](@ref)
"
logcdf(d::Tilted, x::Real) = log(cdf(d, x))

@doc "

Compute the complementary cumulative distribution function by integrating the
tilted density over the upper tail, so the far tail keeps its
relative precision.

See also: [`cdf`](@ref)
"
ccdf(d::Tilted, x::Real) = _replayed(_plain_ccdf, d, x)

function _plain_ccdf(d::Tilted, x::Real)
    _before_start(d.dist, x, minimum(d)) &&
        return one(float(x) * d.rate * exp(d.logmgf))
    x >= maximum(d) && return zero(float(x) * d.rate * exp(d.logmgf))
    return _numeric_tilt_ccdf(d, x)
end

@doc "

Compute the log complementary cumulative distribution function.

See also: [`ccdf`](@ref)
"
logccdf(d::Tilted, x::Real) = log(ccdf(d, x))

@doc "

Compute the quantile by inverting the numeric `cdf`.

See also: [`cdf`](@ref)
"
quantile(d::Tilted, p::Real) = _replayed(_bracketed_quantile, d, p)

@doc "

Compute the inverse log complementary cumulative distribution function.

See also: [`quantile`](@ref), [`logccdf`](@ref)
"
invlogccdf(d::Tilted, lp::Real) = quantile(d, -expm1(lp))

# Draw by inverting the cdf.
Base.rand(rng::AbstractRNG, d::Tilted) = quantile(d, rand(rng))

# A tilt normalises the law, so it is proper whatever the base.
occurrence_probability(d::Tilted) = one(float(d.rate))

get_dist(d::Tilted) = d.dist
