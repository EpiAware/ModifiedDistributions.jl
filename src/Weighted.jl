@doc "

A distribution wrapper that applies a weight to the log-probability of an
underlying distribution.
This is primarily used where observations have associated counts or weights.

Only the `logpdf` method is affected by the weight - all other methods (pdf,
cdf, sampling, etc.) delegate directly to the underlying distribution.

# Weight Types Supported

The `Weighted` struct supports three different weight scenarios:

1. **Real weights**: Constructor weight is a specific value (e.g., `2.5`)
2. **Missing weights**: Constructor weight is `missing`, allowing weights to be
   provided at observation time via joint observations `(value = x, weight = w)`
3. **Zero weights**: Handled specially to return `-Inf` and avoid NaN from
   `0 * -Inf`

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# Single weighted observation
d = LogNormal(1.5, 0.5)
wd = weight(d, 10.0)  # Observation with weight/count of 10

# Weighted log-probability calculation
observed_value = 2.0
weighted_logpdf = logpdf(wd, observed_value)

# Compare with manual calculation
manual_logpdf = 10.0 * logpdf(d, observed_value)
weighted_logpdf ≈ manual_logpdf

# output

true
```
"
struct Weighted{D, T <: Union{Real, Missing}, S <: ValueSupport} <:
    AbstractModifiedDistribution{Univariate, S}
    "The underlying distribution being weighted."
    dist::D
    "The weight to apply to log-probabilities."
    weight::T

    function Weighted(
            dist::D, weight::T
        ) where {D, T <: Union{Real, Missing}}
        _check_base_dist(dist)
        _check_weight(weight)
        return new{D, T, _value_support(D)}(dist, weight)
    end
end

_check_weight(::Missing) = missing
_check_weight(w) = w < 0 ? _throw_negative_weight(w) : w
@noinline _throw_negative_weight(w) =
    throw(ArgumentError("weight must be non-negative; got $(w)"))

# Constructor functions.

@doc "

Create a weighted distribution where the log-probability is scaled by `w`.

A `Weighted` distribution will contribute `w * logpdf(dist, x)` to the
log-probability when evaluating `logpdf(weighted_dist, x)`.
The result is a distribution that samples as `dist` does, so a model that uses
it can still simulate.

A weight belongs to the whole distribution of a record, so apply it last.
Every modifier, and `truncated` and `censored`, keeps it on the outside.
A `MixtureModel` with a weighted part is refused when every part is a modified
or weighted law.
A plain law beside a weighted one cannot be caught, and the `logpdf` of that
mixture is wrong with no error, so weight the mixture instead.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

# For aggregated count data
y_obs = 3.5  # Observed value
n_count = 25  # Number of times this value was observed

d = Normal(2.0, 1.0)
weighted_d = weight(d, n_count)

# Weighted log-probability calculation
weighted_logpdf = logpdf(weighted_d, y_obs)
weighted_logpdf ≈ n_count * logpdf(d, y_obs)

# output

true
```
"
function weight(dist, w::Real)
    return Weighted(dist, w)
end

@doc raw"""

Create a product distribution of weighted distributions, each with a different
weight.

A `Product` distribution of `Weighted` distributions suitable for vectorised
observations.

# Arguments
- `dist`: The univariate distribution to be replicated and weighted for each observation
- `weights`: Vector of weights to apply to each copy of the distribution

# Examples
```jldoctest
using ModifiedDistributions, Distributions

y_obs = [3.5, 4.2, 3.8]  # Observed values
n_counts = [25, 10, 15]  # Counts for each observation

d = Normal(2.0, 1.0)
weighted_dists = weight(d, n_counts)

# Weighted log-probability calculation
weighted_logpdf = logpdf(weighted_dists, y_obs)
weighted_logpdf ≈ sum(n_counts .* logpdf.(d, y_obs))

# output

true
```

# See also
- [`Weighted`](@ref): The underlying weighted distribution type
"""
function weight(dist, weights::AbstractVector{<:Real})
    return product_distribution([Weighted(dist, w) for w in weights])
end

@doc "

Create a weighted distribution with missing constructor weight.

Useful for creating distributions where weights will be provided at observation
time. Uses `missing` as constructor weight, enabling observation weight to be
used directly.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = Normal(2.0, 0.5)

# Create weighted distribution with missing constructor weight
weighted_dist = weight(d)

# Weight provided at observation time via joint observations
round(logpdf(weighted_dist, (value = 3.5, weight = 25)); digits = 4)

# output

-118.1448
```
"
function weight(dist)
    return Weighted(dist, missing)
end

# Distributions.jl interface - basic properties.

# Weight doesn't affect element type.
_own_partype(::Weighted{D, T}) where {D, T <: Real} = T

Base.eltype(::Type{<:Weighted{D, T}}) where {D, T} = _dist_eltype(D)
minimum(d::Weighted) = minimum(get_dist(d))
maximum(d::Weighted) = maximum(get_dist(d))
insupport(d::Weighted, x::Real) = _insupport(get_dist(d), x)
params(d::Weighted) = (params(get_dist(d))..., d.weight)

# Probability density functions.

@doc "

Return the probability density from the underlying distribution (unweighted).

See also: [`logpdf`](@ref)
"
function pdf(d::Weighted, x::Real)
    return _ask(pdf_ad_safe, get_dist(d), x)
end

# The `-Inf` sentinel for a missing or zero weight, seeded from the promoted
# weight/distribution type so ForwardDiff Duals survive the zero-weight branch
# without evaluating the underlying logpdf.
function _weight_sentinel(dist, weight)
    wtype = ismissing(weight) ? Bool : typeof(weight)
    T = float(promote_type(wtype, _dist_eltype(typeof(dist))))
    return oftype(zero(T), -Inf)
end

# Weighted logpdf computation with validation. Missing or zero weights
# short-circuit to the `-Inf` sentinel.
function _logpdf(dist, value, weight)
    if ismissing(weight) || weight == 0
        return _weight_sentinel(dist, weight)
    end
    return weight * _inner_logpdf(dist, value)
end

@doc "

Return the weighted log-probability for scalar observations.

See also: [`pdf`](@ref)
"
function logpdf(d::Weighted, x::Real)
    return _logpdf(get_dist(d), x, d.weight)
end

@doc "

Return the weighted log-probability for a vector of observations, per point.

The whole batch reaches the base distribution in one `logpdf` call when it
provides a batched implementation, then the weight applies elementwise with
the scalar missing/zero-weight sentinel semantics (`-Inf` per point,
AD-safe promoted eltype). A vector observation on a single `Weighted` is
per-point (a vector result), unlike the `Product{<:Weighted}` joint-scalar
convention.

See also: [`pdf`](@ref)
"
function logpdf(d::Weighted, x::AbstractVector{<:Real})
    w = d.weight
    if ismissing(w) || w == 0
        return fill(_weight_sentinel(get_dist(d), w), length(x))
    end
    return w .* _batched_eval(logpdf, get_dist(d), x)
end

@doc "

Return the weighted log-probability for joint observations as NamedTuple.

Combines constructor weight with observation weight via multiplication.
Expected format: `(value = x, weight = w)`.

See also: [`pdf`](@ref)
"
function logpdf(d::Weighted, obs::NamedTuple{(:value, :weight)})
    final_weight = combine_weights(d.weight, _check_weight(obs.weight))
    return _logpdf(get_dist(d), obs.value, final_weight)
end

# Product distribution logpdf methods.

# A product of `Weighted` components. `product_distribution` returns a
# `Product` when every component shares one value support and a
# `ProductDistribution` when the supports are mixed (e.g. a continuous and a
# discrete law, `product_distribution(weight.([Normal(), Poisson(2.0)]))`).
# `ProductDistribution` is not public in Distributions, so it is qualified
# rather than imported.
const _WeightedProduct = Union{
    Product{<:ValueSupport, <:Weighted, <:AbstractVector{<:Weighted}},
    Distributions.ProductDistribution{1, 0, <:AbstractVector{<:Weighted}},
}
_weighted_components(d::Product) = d.v
_weighted_components(d::Distributions.ProductDistribution) = d.dists

# Product logpdf over a vector of `Weighted` components: the weighted sum of
# the base logpdfs. A missing or zero combined weight gives a `-Inf` term,
# seeded from that term's base logpdf so ForwardDiff Duals survive the branch.
# Plain loops with no closures keep strict Enzyme (no runtime activity)
# working: the constant values and weights never share a closure or
# container with the active component laws.
function _logpdf_product(d::_WeightedProduct, values, obs_weights)
    components = _weighted_components(d)
    _check_observed(length(components), values, obs_weights)
    lps = _batched_base_logpdfs(components, values)
    acc = _weighted_term(components, values, lps, obs_weights, 1)
    for i in 2:length(components)
        acc += _weighted_term(components, values, lps, obs_weights, i)
    end
    return acc
end

# One value per component, and one weight per value unless none is observed.
function _check_observed(n, values, weights)
    length(values) == n && (ismissing(weights) || length(weights) == n) ||
        throw(
        DimensionMismatch(
            "expected $n value(s), each with a weight; got " *
                "$(length(values)) value(s) and " *
                "$(ismissing(weights) ? "no" : length(weights)) weight(s)"
        )
    )
    return nothing
end

function _weighted_term(components, values, lps, obs_weights, i)
    wd = components[i]
    lp = _base_logpdf(wd, values[i], lps, i)
    w = combine_weights(wd.weight, _obs_weight(obs_weights, i))
    (ismissing(w) || w == 0) && return oftype(float(lp), -Inf)
    return w * lp
end

_base_logpdf(wd, v, ::Nothing, i) = _inner_logpdf(wd.dist, v)
_base_logpdf(wd, v, lps, i) = lps[i]

_obs_weight(w, i) = _check_weight(w)
_obs_weight(w::AbstractVector, i) = _check_weight(w[i])

# The base logpdfs from one vectorised `logpdf(dist, values)` call, or
# `nothing` to score each component in turn. The batched call is taken only
# when every component wraps the same distribution and that distribution
# provides a specialised batched `logpdf` (`_has_batched_method`). Both
# conditions are on the data (the wrapped distribution's type and object
# identity), never on a sampled parameter value, so the branch is AD-safe.
function _batched_base_logpdfs(components, values)
    shared = _shared_weighted_dist(components)
    shared === nothing && return nothing
    _has_batched_method(logpdf, shared) || return nothing
    return logpdf(shared, collect(values))
end

# The single underlying distribution shared by every `Weighted` component, or
# `nothing` when they are not all the same object. Identity (`===`) keeps the
# branch data-driven, so it is AD-safe. An empty vector has no shared
# distribution.
function _shared_weighted_dist(components)
    isempty(components) && return nothing
    first_dist = first(components).dist
    for wd in components
        wd.dist === first_dist || return nothing
    end
    return first_dist
end

@doc raw"""

Efficient vectorised log-probability computation for a product of
[`Weighted`](@ref) components with joint observations.

The product may be a `Product` (all components share one value support) or a
`ProductDistribution` (mixed supports, e.g. `product_distribution(weight.([Normal(), Poisson(2.0)]))`).

Handles joint observations and weight stacking.
Expected format: `(values = [...], weights = [...])`.

See also: [`logpdf`](@ref)
"""
function logpdf(d::_WeightedProduct, obs::NamedTuple{(:values, :weights)})
    return _logpdf_product(d, obs.values, obs.weights)
end

@doc "

Efficient vectorised log-probability computation for a product of
[`Weighted`](@ref) components (a `Product`, or a `ProductDistribution` when
the supports are mixed) with vector observations.

See also: [`logpdf`](@ref)
"
function logpdf(d::_WeightedProduct, x::AbstractVector{<:Real})
    return _logpdf_product(d, x, missing)  # No observation weights
end

# Log-likelihood methods for weighted distributions.

@doc "

Compute log-likelihood for single Weighted distribution with joint observations.

Handles joint observations as NamedTuple: `(value = x, weight = w)`.

See also: [`logpdf`](@ref)
"
function loglikelihood(d::Weighted, obs::NamedTuple{(:value, :weight)})
    return logpdf(d, obs)
end

@doc "

Compute log-likelihood for single Weighted distribution with vectorised joint
observations.

Handles joint observations as NamedTuple: `(values = [...], weights = [...])`.
This is useful when a single weighted distribution is used with multiple
observations.

See also: [`logpdf`](@ref)
"
function loglikelihood(d::Weighted, obs::NamedTuple{(:values, :weights)})
    _check_observed(length(obs.values), obs.values, obs.weights)
    return sum(
        logpdf(d, (value = v, weight = w))
            for (v, w) in zip(obs.values, obs.weights)
    )
end

@doc "

Compute log-likelihood for a product of [`Weighted`](@ref) components (a
`Product`, or a `ProductDistribution` when the supports are mixed) with joint
observations.

Handles joint observations as NamedTuple: `(values = [...], weights = [...])`.

See also: [`logpdf`](@ref)
"
function loglikelihood(
        d::_WeightedProduct,
        obs::NamedTuple{(:values, :weights)}
    )
    return logpdf(d, obs)
end

# A record under any other names.
for f in (:logpdf, :loglikelihood)
    @eval function $f(d::Union{Weighted, _WeightedProduct}, obs::NamedTuple)
        return _throw_record_names(obs)
    end
end
@noinline function _throw_record_names(obs)
    throw(
        ArgumentError(
            "cannot read a weighted observation from `$(keys(obs))`; give " *
                "`logpdf` one as `(value = x, weight = w)`, or " *
                "`loglikelihood` several as `(values = xs, weights = ws)`, " *
                "with the names in that order"
        )
    )
end

# Other distribution interface methods (delegate to underlying distribution).

# Summary statistics describe the underlying distribution: the weight only
# affects `logpdf`, so these delegate directly. `mean`/`var` are imported at
# the top of the module; the rest are extended by qualified name.
for f in (:mean, :var, :std, :mode, :median, :skewness, :kurtosis, :entropy)
    @eval Distributions.$f(d::Weighted) = Distributions.$f(get_dist(d))
end

@doc "

Compute the cumulative distribution function (delegates to underlying
distribution).

See also: [`logcdf`](@ref)
"
function cdf(d::Weighted, x::Real)
    return cdf_ad_safe(get_dist(d), x)
end

@doc "

Compute the log cumulative distribution function (delegates to underlying
distribution).

See also: [`cdf`](@ref)
"
function logcdf(d::Weighted, x::Real)
    return logcdf_ad_safe(get_dist(d), x)
end

@doc "

Compute the complementary cumulative distribution function (delegates to
underlying distribution).

See also: [`cdf`](@ref)
"
function ccdf(d::Weighted, x::Real)
    return ccdf_ad_safe(get_dist(d), x)
end

@doc "

Compute the log complementary cumulative distribution function (delegates to
underlying distribution).

See also: [`logcdf`](@ref)
"
function logccdf(d::Weighted, x::Real)
    return logccdf_ad_safe(get_dist(d), x)
end

# Vector observations delegate the whole batch to the base distribution
# (the weight only touches `logpdf`), taking a single batched call when
# the base provides one. Per-point results, unlike Product{<:Weighted}.
for f in (:pdf, :cdf, :logcdf, :ccdf, :logccdf)
    @eval function Distributions.$f(d::Weighted, x::AbstractVector{<:Real})
        return _batched_eval(Distributions.$f, get_dist(d), x)
    end
end

@doc "

Compute the quantile function (delegates to underlying distribution).

See also: [`cdf`](@ref)
"
function quantile(d::Weighted, p::Real)
    return quantile_ad_safe(get_dist(d), p)
end

@doc "

Compute the log-survival quantile (delegates to the underlying distribution).

See also: [`cdf`](@ref), `invlogccdf`
"
function invlogccdf(d::Weighted, lp::Real)
    return _invlogccdf(get_dist(d), lp)
end

@doc "

Generate a random sample (delegates to underlying distribution).

See also: [`quantile`](@ref)
"
Base.rand(rng::AbstractRNG, d::Weighted) = rand(rng, get_dist(d))

@doc "

Create a sampler for efficient sampling (delegates to underlying distribution).

See also: [`rand`](@ref)
"
# The weight never touches sampling, so batch sampling uses the base
# distribution's specialised sampler directly. Re-wrapping it in `Weighted`
# would crash for bases whose sampler is a dedicated sampler object rather
# than a distribution (Gamma, Poisson).
sampler(d::Weighted{<:Distributions.Sampleable}) = sampler(get_dist(d))
sampler(d::Weighted) = d

# Helper functions for observation and weight processing.

@doc "

Combine constructor weight with observation weight using dispatch-based rules.

Weight combination rules:
- `missing, missing → missing` (both missing means no weight)
- `w1, missing → w1` (use constructor weight)
- `missing, w2 → w2` (use observation weight)
- `w1, w2 → w1 * w2` (multiply weights)

# Vector Extensions

For Product distributions, additional methods handle vectorised weight
combinations:
- `Vector, Vector → combine_weights.(vector1, vector2)` (element-wise
  combination)
- `Vector, missing → Vector` (keep constructor weights)
- `Vector, scalar → [combine_weights(w, scalar) for w in Vector]` (broadcast
  scalar)

# Arguments
- `constructor_weights`: the weight (or vector of weights) given to
  [`weight`](@ref), or `missing`.
- `obs_weight`: the weight supplied with the observation, or `missing`.

# Examples
```jldoctest
using ModifiedDistributions

(
    ModifiedDistributions.combine_weights(2.0, 3.0),
    ModifiedDistributions.combine_weights(2.0, missing),
    ModifiedDistributions.combine_weights(missing, missing),
    ModifiedDistributions.combine_weights([1.0, 2.0], 3.0),
)

# output

(6.0, 2.0, missing, [3.0, 6.0])
```
"
function combine_weights(::Missing, ::Missing)
    return missing
end

function combine_weights(w1, ::Missing)
    return w1
end

function combine_weights(::Missing, w2)
    return w2
end

function combine_weights(w1, w2)
    # Handle zero weights to avoid NaN from 0 * Inf. Seed the zero from the
    # promoted product type so all branches agree (and ForwardDiff Duals
    # are not stripped on the zero-weight branch).
    T = promote_type(typeof(w1), typeof(w2))
    (w1 == 0 || w2 == 0) && return zero(T)
    return w1 * w2
end

# Vector extensions for Product distributions.
function combine_weights(
        constructor_weights::AbstractVector, obs_weights::AbstractVector
    )
    return combine_weights.(constructor_weights, obs_weights)
end

function combine_weights(constructor_weights::AbstractVector, ::Missing)
    return constructor_weights
end

function combine_weights(constructor_weights::AbstractVector, obs_weight::Real)
    return [combine_weights(w, obs_weight) for w in constructor_weights]
end
