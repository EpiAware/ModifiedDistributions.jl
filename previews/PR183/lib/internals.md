# Internal Documentation

Documentation for `ModifiedDistributions`'s internal interface.

## Contents
- [Internal Documentation](internals#Internal-Documentation)
    - [Contents](internals#contents)
    - [Index](internals#index)
    - [Internal API](internals#Internal-API)

## Index
- [`ModifiedDistributions.CumulativeOp`](#ModifiedDistributions.CumulativeOp)
- [`ModifiedDistributions.ThinOp`](#ModifiedDistributions.ThinOp)
- [`Base.rand`](#Base.rand)
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Weighted,%20NamedTuple{(:value,%20:weight)}})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Weighted,%20AbstractVector{<:Real}})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Statistics.mean`](#Statistics.mean-Tuple{ModifiedDistributions.Affine})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Statistics.var`](#Statistics.var-Tuple{ModifiedDistributions.Affine})
- [`StatsAPI.loglikelihood`](#StatsAPI.loglikelihood-Tuple{ModifiedDistributions.Weighted,%20NamedTuple{(:values,%20:weights)}})
- [`StatsAPI.loglikelihood`](#StatsAPI.loglikelihood-Tuple{ModifiedDistributions.Weighted,%20NamedTuple{(:value,%20:weight)}})

## Internal API

ModifiedDistributions.CumulativeOp

```julia
struct CumulativeOp
```

The forward op carried by [`cumulative`](/lib/public#ModifiedDistributions.cumulative): accumulate a downstream count series with a running sum.

**See also**
- [`cumulative`](/lib/public#ModifiedDistributions.cumulative): the constructor verb.

---

**Fields**

ModifiedDistributions.ThinOp

```julia
struct ThinOp{T<:Real}
```

The forward op carried by [`thin`](/lib/public#ModifiedDistributions.thin): multiply a downstream count series by a fixed factor (thinning / rescaling of expected counts). Read the factor through [`get_factor`](/lib/public#ModifiedDistributions.get_factor) and [`thin_factors`](/lib/public#ModifiedDistributions.thin_factors).

**See also**
- [`thin`](/lib/public#ModifiedDistributions.thin): the constructor verb.

---

**Fields**
- `factor::Real`: The fixed multiplicative factor applied to the series.

Distributions.ccdf

```julia
ccdf(d::ModifiedDistributions.Affine, y::Real) -> Any

```

Compute the complementary cumulative distribution function via change of variables (avoids the `1 - cdf` fallback, keeping precision in the upper tail).

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`logccdf`](/lib/internals#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.ccdf

```julia
ccdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the complementary cumulative distribution function for a vector of observations, per point (a single batched inner call when available).

See also: [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.ccdf

```julia
ccdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Compute the complementary cumulative distribution function (delegates to underlying distribution).

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

>
> Missing docstring for `ModifiedDistributions.ccdf(::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.ccdf(::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}, ::Real)`. Check Documenter's build log for details.
>

Distributions.ccdf

```julia
ccdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the complementary cumulative distribution function by integrating the tilted density over the upper tail, so the far tail keeps its relative precision.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.ccdf

```julia
ccdf(d::ModifiedDistributions.TimeThinned, x::Real) -> Any

```

Compute the complementary cumulative distribution function: the mass of the event not being observed plus the observed mass after `x`, the latter integrated over the upper tail.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.cdf

```julia
cdf(d::ModifiedDistributions.Affine, y::Real) -> Any

```

Compute the cumulative distribution function.

See also: [`logcdf`](/lib/internals#Distributions.logcdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.cdf

```julia
cdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the cumulative distribution function for a vector of observations, per point (a single batched inner call when available).

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.cdf

```julia
cdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Compute the cumulative distribution function (delegates to underlying distribution).

See also: [`logcdf`](/lib/internals#Distributions.logcdf-Tuple{ModifiedDistributions.Affine,%20Real})

>
> Missing docstring for `ModifiedDistributions.cdf(::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.cdf(::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}, ::Real)`. Check Documenter's build log for details.
>

Distributions.cdf

```julia
cdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the cumulative distribution function by numeric integration of the tilted density.

See also: [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.cdf

```julia
cdf(d::ModifiedDistributions.TimeThinned, x::Real) -> Any

```

Compute the cumulative distribution function by numeric integration. It reaches the mass, not one, as `x` grows.

See also: [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.invlogccdf

```julia
invlogccdf(d::ModifiedDistributions.Affine, lp::Real) -> Any

```

Compute the inverse log complementary cumulative distribution function.

See also: [`logccdf`](/lib/internals#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.invlogccdf

```julia
invlogccdf(
    d::ModifiedDistributions.Weighted,
    lp::Real
) -> Any

```

Compute the log-survival quantile (delegates to the underlying distribution).

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real}), `invlogccdf`

>
> Missing docstring for `ModifiedDistributions.invlogccdf(::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.invlogccdf(::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.invlogccdf(::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Modified{<:Any, <:Real, <:ModifiedDistributions.HazardLink, Distributions.Continuous}}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.invlogccdf(::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}, ::Real)`. Check Documenter's build log for details.
>

Distributions.invlogccdf

```julia
invlogccdf(d::ModifiedDistributions.Tilted, lp::Real) -> Any

```

Compute the inverse log complementary cumulative distribution function.

See also: [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real}), [`logccdf`](/lib/internals#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.invlogccdf

```julia
invlogccdf(
    d::ModifiedDistributions.TimeThinned,
    lp::Real
) -> Any

```

Compute the inverse log complementary cumulative distribution function.

See also: [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real}), [`logccdf`](/lib/internals#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logccdf

```julia
logccdf(d::ModifiedDistributions.Affine, y::Real) -> Any

```

Compute the log complementary cumulative distribution function.

See also: [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logccdf

```julia
logccdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the log complementary cumulative distribution function for a vector of observations, per point (a single batched inner call when available).

See also: [`logccdf`](/lib/internals#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logccdf

```julia
logccdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Compute the log complementary cumulative distribution function (delegates to underlying distribution).

See also: [`logcdf`](/lib/internals#Distributions.logcdf-Tuple{ModifiedDistributions.Affine,%20Real})

>
> Missing docstring for `ModifiedDistributions.logccdf(::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.logccdf(::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.logccdf(::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Modified{<:Any, <:Real, <:ModifiedDistributions.HazardLink, Distributions.Continuous}}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.logccdf(::ModifiedDistributions.Modified{<:Any, <:ModifiedDistributions.PiecewiseEffect, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.logccdf(::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}, ::Real)`. Check Documenter's build log for details.
>

Distributions.logccdf

```julia
logccdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the log complementary cumulative distribution function.

See also: [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logccdf

```julia
logccdf(
    d::ModifiedDistributions.TimeThinned,
    x::Real
) -> Any

```

Compute the log complementary cumulative distribution function.

See also: [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logcdf

```julia
logcdf(d::ModifiedDistributions.Affine, y::Real) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logcdf

```julia
logcdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the log cumulative distribution function for a vector of observations, per point (a single batched inner call when available).

See also: [`logcdf`](/lib/internals#Distributions.logcdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logcdf

```julia
logcdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Compute the log cumulative distribution function (delegates to underlying distribution).

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

>
> Missing docstring for `ModifiedDistributions.logcdf(::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.logcdf(::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}, ::Real)`. Check Documenter's build log for details.
>

Distributions.logcdf

```julia
logcdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logcdf

```julia
logcdf(d::ModifiedDistributions.TimeThinned, x::Real) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

StatsAPI.loglikelihood

```julia
loglikelihood(
    d::ModifiedDistributions.Weighted,
    obs::NamedTuple{(:value, :weight)}
) -> Any

```

Compute log-likelihood for single Weighted distribution with joint observations.

Handles joint observations as NamedTuple: `(value = x, weight = w)`.

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

StatsAPI.loglikelihood

```julia
loglikelihood(
    d::ModifiedDistributions.Weighted,
    obs::NamedTuple{(:values, :weights)}
) -> Any

```

Compute log-likelihood for single Weighted distribution with vectorised joint observations.

Handles joint observations as NamedTuple: `(values = [...], weights = [...])`. This is useful when a single weighted distribution is used with multiple observations.

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

>
> Missing docstring for `ModifiedDistributions.loglikelihood(::Union{Distributions.Product{<:Distributions.ValueSupport, <:ModifiedDistributions.Weighted, <:AbstractVector{<:ModifiedDistributions.Weighted}}, Distributions.ProductDistribution{1, 0, <:AbstractVector{<:ModifiedDistributions.Weighted}}}, ::NamedTuple{(:values, :weights)})`. Check Documenter's build log for details.
>

Distributions.logpdf

```julia
logpdf(d::ModifiedDistributions.Affine, y::Real) -> Any

```

Compute the log probability density function via change of variables. For a continuous inner distribution this includes the log-Jacobian `-log(scale)`. For an inner law on a lattice the mass moves without it, and a point off the rescaled lattice has no mass.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logpdf

```julia
logpdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the log probability density for a vector of observations, per point.

The whole transformed batch reaches the inner distribution in one call when it provides a batched `logpdf`. A vector observation on a modifier is per-point (a vector result), unlike the `Product{<:Weighted}` joint-scalar convention.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logpdf

```julia
logpdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Return the weighted log-probability for scalar observations.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logpdf

```julia
logpdf(
    d::ModifiedDistributions.Weighted,
    x::AbstractVector{<:Real}
) -> Any

```

Return the weighted log-probability for a vector of observations, per point.

The whole batch reaches the base distribution in one `logpdf` call when it provides a batched implementation, then the weight applies elementwise with the scalar missing/zero-weight sentinel semantics (`-Inf` per point, AD-safe promoted eltype). A vector observation on a single `Weighted` is per-point (a vector result), unlike the `Product{<:Weighted}` joint-scalar convention.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logpdf

```julia
logpdf(
    d::ModifiedDistributions.Weighted,
    obs::NamedTuple{(:value, :weight)}
) -> Any

```

Return the weighted log-probability for joint observations as NamedTuple.

Combines constructor weight with observation weight via multiplication. Expected format: `(value = x, weight = w)`.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real})

>
> Missing docstring for `ModifiedDistributions.logpdf(::Union{Distributions.Product{<:Distributions.ValueSupport, <:ModifiedDistributions.Weighted, <:AbstractVector{<:ModifiedDistributions.Weighted}}, Distributions.ProductDistribution{1, 0, <:AbstractVector{<:ModifiedDistributions.Weighted}}}, ::NamedTuple{(:values, :weights)})`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.logpdf(::Union{Distributions.Product{<:Distributions.ValueSupport, <:ModifiedDistributions.Weighted, <:AbstractVector{<:ModifiedDistributions.Weighted}}, Distributions.ProductDistribution{1, 0, <:AbstractVector{<:ModifiedDistributions.Weighted}}}, ::AbstractVector{<:Real})`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.logpdf(::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.logpdf(::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.logpdf(::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Modified{<:Any, <:Real, <:ModifiedDistributions.HazardLink, Distributions.Continuous}}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.logpdf(::ModifiedDistributions.Modified{<:Any, <:ModifiedDistributions.PiecewiseEffect, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.logpdf(::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}, ::Real)`. Check Documenter's build log for details.
>

Distributions.logpdf

```julia
logpdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the log probability density, `logpdf(dist, x) + rate * x - logmgf`.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logpdf

```julia
logpdf(d::ModifiedDistributions.TimeThinned, x::Real) -> Any

```

Compute the log probability density, `log(p(x)) + logpdf(dist, x)`.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real})

>
> Missing docstring for `ModifiedDistributions.logpdf(::ModifiedDistributions.ConditionedOn{<:Any, <:Any, <:Any, Distributions.Univariate}, ::Real)`. Check Documenter's build log for details.
>

Statistics.mean

```julia
mean(d::ModifiedDistributions.Affine) -> Any

```

Compute the mean via the affine transform of the inner mean.

See also: [`var`](/lib/internals#Statistics.var-Tuple{ModifiedDistributions.Affine})

>
> Missing docstring for `ModifiedDistributions.mean(::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Tilted, ModifiedDistributions.TimeThinned})`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.mean(::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete})`. Check Documenter's build log for details.
>

Distributions.pdf

```julia
pdf(d::ModifiedDistributions.Affine, y::Real) -> Any

```

Compute the probability density function.

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.pdf

```julia
pdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the probability density for a vector of observations, per point (one batched inner call through the vector [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})).

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.pdf

```julia
pdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Return the probability density from the underlying distribution (unweighted).

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

>
> Missing docstring for `ModifiedDistributions.pdf(::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.pdf(::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}, ::Real)`. Check Documenter's build log for details.
>

Distributions.pdf

```julia
pdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the probability density function.

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.pdf

```julia
pdf(d::ModifiedDistributions.TimeThinned, x::Real) -> Any

```

Compute the probability density function.

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

>
> Missing docstring for `ModifiedDistributions.pdf(::ModifiedDistributions.ConditionedOn{<:Any, <:Any, <:Any, Distributions.Univariate}, ::Real)`. Check Documenter's build log for details.
>

Statistics.quantile

```julia
quantile(d::ModifiedDistributions.Affine, p::Real) -> Any

```

Compute the quantile function (inverse CDF).

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real}), `invlogccdf`

Statistics.quantile

```julia
quantile(d::ModifiedDistributions.Weighted, p::Real) -> Any

```

Compute the quantile function (delegates to underlying distribution).

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

>
> Missing docstring for `ModifiedDistributions.quantile(::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.quantile(::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.quantile(::ModifiedDistributions.Modified{<:Any, <:ModifiedDistributions.PiecewiseEffect, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous}, ::Real)`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.quantile(::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}, ::Real)`. Check Documenter's build log for details.
>

Statistics.quantile

```julia
quantile(d::ModifiedDistributions.Tilted, p::Real) -> Any

```

Compute the quantile by inverting the numeric `cdf`.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

Statistics.quantile

```julia
quantile(
    d::ModifiedDistributions.TimeThinned,
    p::Real
) -> Any

```

Compute the quantile by inverting the numeric `cdf`. A level above the occurrence probability has no quantile and throws a `DomainError`.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

Base.rand

```julia
rand(
    rng::Random.AbstractRNG,
    d::ModifiedDistributions.Affine
) -> Any

```

Generate a random sample by transforming an inner draw.

See also: [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

```julia
rand(
    rng::Random.AbstractRNG,
    d::ModifiedDistributions.Weighted
) -> Any

```

Generate a random sample (delegates to underlying distribution).

See also: [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

```julia
rand(
    rng::Random.AbstractRNG,
    d::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D
) -> Any

```

Generate a random sample by hazard inversion of the modified survival.

See also: `invlogccdf`, [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

```julia
rand(
    rng::Random.AbstractRNG,
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}
) -> Any

```

Generate a random sample by inversion of the reconstructed PMF.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real}), `invlogccdf`

```julia
rand([rng::AbstractRNG,] s::Sampleable)
```

Generate one sample for `s`.

```julia
rand([rng::AbstractRNG,] s::Sampleable, n::Int)
```

Generate `n` samples from `s`. The form of the returned object depends on the variate form of `s`:
- When `s` is univariate, it returns a vector of length `n`.

- When `s` is multivariate, it returns a matrix with `n` columns.

- When `s` is matrix-variate, it returns an array, where each element is a sample matrix.
    rand([rng::AbstractRNG,] s::Sampleable, dim1::Int, dim2::Int...)   rand([rng::AbstractRNG,] s::Sampleable, dims::Dims)

Generate an array of samples from `s` whose shape is determined by the given dimensions.

```julia
rand(rng::AbstractRNG, d::UnivariateDistribution)
```

Generate a scalar sample from `d`. The general fallback is `quantile(d, rand())`.

```julia
rand(::AbstractRNG, ::Distributions.AbstractMvNormal)
```

Sample a random vector from the provided multi-variate normal distribution.

```julia
rand(::AbstractRNG, ::Sampleable)
```

Samples from the sampler and returns the result.

```julia
rand(d::Union{UnivariateMixture, MultivariateMixture})
```

Draw a sample from the mixture model `d`.

```julia
rand(d::Union{UnivariateMixture, MultivariateMixture}, n)
```

Draw `n` samples from `d`.

Statistics.var

```julia
var(d::ModifiedDistributions.Affine) -> Any

```

Compute the variance via the affine transform of the inner variance.

See also: [`mean`](/lib/internals#Statistics.mean-Tuple{ModifiedDistributions.Affine})

>
> Missing docstring for `ModifiedDistributions.var(::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Tilted, ModifiedDistributions.TimeThinned})`. Check Documenter's build log for details.
>

>
> Missing docstring for `ModifiedDistributions.var(::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete})`. Check Documenter's build log for details.
>
