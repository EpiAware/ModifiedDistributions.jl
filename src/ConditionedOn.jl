# A distribution conditioned on an event: the law of `X` given that
# `pred(X)` holds. Draws are rejection samples of the base. The density is
# `pdf(base, x) / P(pred)` where the condition holds, so it needs the
# probability of the condition, which the caller supplies.

@doc raw"

A distribution conditioned on an event: the law of ``X`` given that
`pred(X)` is true.

Construct it with [`conditioned_on`](@ref)`(dist, pred; prob, max_tries)`.
It wraps any distribution, a composed law included: `pred` receives exactly what
`rand` returns for the base, whether a number or a record of draws.

- `rand` draws from the base until `pred` holds, and throws an error after
  `max_tries` draws that all fail.
- `logpdf` is `logpdf(dist, x) - log(prob)` where `pred(x)` holds and `-Inf`
  elsewhere. It needs `prob`, the probability of the condition under the
  base: a number, or a function of the base law, so that it moves with fitted
  parameters. Without `prob`, `logpdf` throws an error.
- `cdf` and `quantile` are not available: they need the probability of the
  condition up to each point, which a general `pred` does not give.

# Fields
- `dist`: the base distribution.
- `pred`: the event, a function from a value to `true` or `false`.
- `prob`: `nothing`, the probability of the event, or a function of the base
  law that returns it.
- `max_tries`: the most draws `rand` tries before it gives up.

See also: [`conditioned_on`](@ref)
"
struct ConditionedOn{D, Q, P, F <: VariateForm, S <: ValueSupport} <:
    AbstractModifiedDistribution{F, S}
    "The base distribution."
    dist::D
    "The event: a function from a value to `true` or `false`."
    pred::Q
    "`nothing`, the probability of the event, or a function of the base law."
    prob::P
    "The most draws `rand` tries before it gives up."
    max_tries::Int

    function ConditionedOn(
            dist::D, pred::Q, prob::P, max_tries::Integer
        ) where {D, Q, P}
        _check_base_dist(dist)
        _check_unweighted(dist)
        max_tries >= 1 || throw(
            ArgumentError("max_tries must be at least 1; got $(max_tries)")
        )
        (prob === nothing || prob isa Function || prob isa Real) || throw(
            ArgumentError(
                "prob must be a probability or a function of the base law; " *
                    "got $(typeof(prob))"
            )
        )
        prob isa Real && !(zero(prob) < prob <= one(prob)) && throw(
            ArgumentError("prob must lie in (0, 1]; got $(prob)")
        )
        return new{D, Q, P, _variate_form(D), _value_support(D)}(
            dist, pred, prob, Int(max_tries)
        )
    end
end

@doc "

Condition a distribution on an event.

`conditioned_on(d, pred)` is the law of `X ~ d` given `pred(X)`.
Draws are rejection samples; `logpdf` needs the probability of the event as
`prob`, either a number or a function of the base law (so it moves with fitted
parameters); see [`ConditionedOn`](@ref).

# Arguments
- `d`: the base distribution.
- `pred`: a function from a value to `true` or `false`.

# Keyword Arguments
- `prob`: the probability of the event under `d`, a number or a function of
  `d`. Needed by `logpdf`.
- `max_tries`: the most draws `rand` tries before it gives up; default `1000`.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = conditioned_on(Exponential(2.0), x -> x > 1.0; prob = b -> ccdf(b, 1.0))
round(logpdf(d, 2.0), digits = 4)

# output

-1.1931
```

See also: [`ConditionedOn`](@ref)
"
function conditioned_on(
        dist, pred::Function; prob = nothing, max_tries::Integer = 1000
    )
    return ConditionedOn(dist, pred, prob, max_tries)
end

# The variate form of the base: that of a `Distribution`, univariate otherwise.
# A composed law is multivariate, and `pred` and `logpdf` take what `rand`
# returns for it.
_variate_form(::Type{<:Distributions.Sampleable{F}}) where {F} = F
_variate_form(::Type) = Univariate

# Distributions.jl interface.

_own_partype(d::ConditionedOn) = d.prob isa Real ? typeof(d.prob) : Union{}

Base.eltype(::Type{<:ConditionedOn{D}}) where {D} = _dist_eltype(D)
minimum(d::ConditionedOn) = minimum(d.dist)
maximum(d::ConditionedOn) = maximum(d.dist)
_conditioned_insupport(d::ConditionedOn, x) = _insupport(d.dist, x) && d.pred(x)
const _UnivariateCond = ConditionedOn{<:Any, <:Any, <:Any, Univariate}
const _MultivariateCond = ConditionedOn{<:Any, <:Any, <:Any, Multivariate}
const _Vec = AbstractVector{<:Real}
const _Record = Union{NamedTuple, Tuple}
insupport(d::_UnivariateCond, x::Real) = _conditioned_insupport(d, x)
insupport(d::_MultivariateCond, x::_Vec) = _conditioned_insupport(d, x)
insupport(d::ConditionedOn, x::_Record) = _conditioned_insupport(d, x)
params(d::ConditionedOn) = params(d.dist)
get_dist(d::ConditionedOn) = d.dist

# The probability of the event, read from `prob`.
_condition_prob(::Nothing, _) = throw(
    ArgumentError(
        "the density of a conditioned law needs the probability of the " *
            "condition: pass `prob` (a number, or a function of the base law)"
    )
)
_condition_prob(prob::Real, _) = prob
_condition_prob(prob::Function, dist) = prob(dist)

# The density at what `rand` returns for the base. Methods are typed by the
# variate form to stay unambiguous with Distributions.jl's own methods; a
# record or tree from a composed law takes the `NamedTuple` or `Tuple` methods.
function _conditioned_logpdf(d::ConditionedOn, x)
    p = _condition_prob(d.prob, d.dist)
    lp = _ask(logpdf, d.dist, x) - log(p)
    return d.pred(x) ? lp : oftype(lp, -Inf)
end

@doc "

Compute the log probability density, `logpdf(dist, x) - log(prob)` where the
condition holds and `-Inf` elsewhere. It needs `prob`.

See also: [`pdf`](@ref)
"
logpdf(d::_UnivariateCond, x::Real) = _conditioned_logpdf(d, x)
logpdf(d::_MultivariateCond, x::_Vec) = _conditioned_logpdf(d, x)
logpdf(d::ConditionedOn, x::_Record) = _conditioned_logpdf(d, x)

@doc "

Compute the probability density function.

See also: [`logpdf`](@ref)
"
pdf(d::_UnivariateCond, x::Real) = exp(logpdf(d, x))
pdf(d::_MultivariateCond, x::_Vec) = exp(logpdf(d, x))
pdf(d::ConditionedOn, x::_Record) = exp(logpdf(d, x))

# A draw by rejection: the first draw of the base that satisfies the event.
function Base.rand(rng::AbstractRNG, d::ConditionedOn)
    for _ in 1:(d.max_tries)
        x = rand(rng, d.dist)
        # A comparison with an event that never happened is `missing`.
        d.pred(x) === true && return x
    end
    throw(
        ErrorException(
            "no draw satisfied the condition in $(d.max_tries) tries; " *
                "the condition is rare under the base, or raise `max_tries`"
        )
    )
end

function Base.rand(rng::AbstractRNG, d::ConditionedOn, n::Int)
    return [rand(rng, d) for _ in 1:n]
end

# The conditional cdf needs the probability of the event up to each point,
# which a general event does not give.
function _no_conditional_cdf(d, name)
    throw(
        ArgumentError(
            "`$(name)` of a conditioned law needs the probability of the " *
                "condition up to each point, which is not available in " *
                "general; use `rand` and `logpdf`"
        )
    )
end
cdf(d::ConditionedOn, ::Real) = _no_conditional_cdf(d, :cdf)
logcdf(d::ConditionedOn, ::Real) = _no_conditional_cdf(d, :logcdf)
ccdf(d::ConditionedOn, ::Real) = _no_conditional_cdf(d, :ccdf)
logccdf(d::ConditionedOn, ::Real) = _no_conditional_cdf(d, :logccdf)
quantile(d::ConditionedOn, ::Real) = _no_conditional_cdf(d, :quantile)
invlogccdf(d::ConditionedOn, ::Real) = _no_conditional_cdf(d, :invlogccdf)

# The moments need an integral over the event, which a general `pred` hides.
function _no_conditional_moment(name)
    throw(
        ArgumentError(
            "the $(name) of a conditioned law is not available for a general " *
                "condition; estimate it from draws with `rand`"
        )
    )
end
mean(::ConditionedOn) = _no_conditional_moment("mean")
var(::ConditionedOn) = _no_conditional_moment("variance")

occurrence_probability(d::ConditionedOn) = one(eltype(d))
