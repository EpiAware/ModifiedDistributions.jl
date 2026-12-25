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
- [`Base.rand`](#Base.rand-Tuple{Random.AbstractRNG,%20ModifiedDistributions.Affine})
- [`Base.rand`](#Base.rand-Tuple{Random.AbstractRNG,%20ModifiedDistributions.Weighted})
- [`Base.rand`](#Base.rand-Tuple{Random.AbstractRNG,%20ModifiedDistributions.Modified{D,%20<:Real,%20ModifiedDistributions.HazardLink{typeof(log),%20typeof(exp)},%20Distributions.Continuous}%20where%20D})
- [`Base.rand`](#Base.rand-Tuple{Random.AbstractRNG,%20ModifiedDistributions.Modified{<:Any,%20<:AbstractVector,%20<:ModifiedDistributions.HazardLink,%20Distributions.Discrete}})
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:Union{Function,%20Real,%20ModifiedDistributions.PiecewiseEffect,%20ModifiedDistributions._Opened},%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous},%20Real})
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:AbstractVector,%20<:ModifiedDistributions.HazardLink,%20Distributions.Discrete},%20Real})
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.ccdf`](#Distributions.ccdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:Union{Function,%20Real,%20ModifiedDistributions.PiecewiseEffect,%20ModifiedDistributions._Opened},%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous},%20Real})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.cdf`](#Distributions.cdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:AbstractVector,%20<:ModifiedDistributions.HazardLink,%20Distributions.Discrete},%20Real})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:Real,%20ModifiedDistributions.HazardLink{typeof(identity),%20typeof(identity)},%20Distributions.Continuous},%20Real})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{ModifiedDistributions.Modified{D,%20<:Real,%20ModifiedDistributions.HazardLink{typeof(log),%20typeof(exp)},%20Distributions.Continuous}%20where%20D,%20Real})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:AbstractVector,%20<:ModifiedDistributions.HazardLink,%20Distributions.Discrete},%20Real})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{Union{ModifiedDistributions.Modified{<:Any,%20<:Union{Function,%20ModifiedDistributions._Opened},%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous},%20ModifiedDistributions.Modified{<:Any,%20<:Real,%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous}},%20Real})
- [`Distributions.invlogccdf`](#Distributions.invlogccdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:Real,%20ModifiedDistributions.HazardLink{typeof(identity),%20typeof(identity)},%20Distributions.Continuous},%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:ModifiedDistributions.PiecewiseEffect,%20ModifiedDistributions.HazardLink{typeof(log),%20typeof(exp)},%20Distributions.Continuous},%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:AbstractVector,%20<:ModifiedDistributions.HazardLink,%20Distributions.Discrete},%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Modified{D,%20<:Real,%20ModifiedDistributions.HazardLink{typeof(log),%20typeof(exp)},%20Distributions.Continuous}%20where%20D,%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{Union{ModifiedDistributions.Modified{<:Any,%20<:Union{Function,%20ModifiedDistributions._Opened},%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous},%20ModifiedDistributions.Modified{<:Any,%20<:Real,%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous}},%20Real})
- [`Distributions.logccdf`](#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:Union{Function,%20Real,%20ModifiedDistributions.PiecewiseEffect,%20ModifiedDistributions._Opened},%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous},%20Real})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:AbstractVector,%20<:ModifiedDistributions.HazardLink,%20Distributions.Discrete},%20Real})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.logcdf`](#Distributions.logcdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Weighted,%20NamedTuple{(:value,%20:weight)}})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Weighted,%20AbstractVector{<:Real}})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:ModifiedDistributions.PiecewiseEffect,%20ModifiedDistributions.HazardLink{typeof(log),%20typeof(exp)},%20Distributions.Continuous},%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.ConditionedOn{<:Any,%20<:Any,%20<:Any,%20Distributions.Univariate},%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:AbstractVector,%20<:ModifiedDistributions.HazardLink,%20Distributions.Discrete},%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{Union{ModifiedDistributions.Modified{<:Any,%20<:Union{Function,%20ModifiedDistributions._Opened},%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous},%20ModifiedDistributions.Modified{<:Any,%20<:Real,%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous}},%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{Union{Distributions.Product{<:Distributions.ValueSupport,%20<:ModifiedDistributions.Weighted,%20<:AbstractVector{<:ModifiedDistributions.Weighted}},%20Distributions.ProductDistribution{1,%200,%20<:AbstractVector{<:ModifiedDistributions.Weighted}}},%20AbstractVector{<:Real}})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{Union{Distributions.Product{<:Distributions.ValueSupport,%20<:ModifiedDistributions.Weighted,%20<:AbstractVector{<:ModifiedDistributions.Weighted}},%20Distributions.ProductDistribution{1,%200,%20<:AbstractVector{<:ModifiedDistributions.Weighted}}},%20NamedTuple{(:values,%20:weights)}})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:Real,%20ModifiedDistributions.HazardLink{typeof(identity),%20typeof(identity)},%20Distributions.Continuous},%20Real})
- [`Distributions.logpdf`](#Distributions.logpdf-Tuple{ModifiedDistributions.Modified{D,%20<:Real,%20ModifiedDistributions.HazardLink{typeof(log),%20typeof(exp)},%20Distributions.Continuous}%20where%20D,%20Real})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20AbstractVector{<:Real}})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:Union{Function,%20Real,%20ModifiedDistributions.PiecewiseEffect,%20ModifiedDistributions._Opened},%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous},%20Real})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.ConditionedOn{<:Any,%20<:Any,%20<:Any,%20Distributions.Univariate},%20Real})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.Modified{<:Any,%20<:AbstractVector,%20<:ModifiedDistributions.HazardLink,%20Distributions.Discrete},%20Real})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Distributions.pdf`](#Distributions.pdf-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Statistics.mean`](#Statistics.mean-Tuple{ModifiedDistributions.Modified{<:Any,%20<:AbstractVector,%20<:ModifiedDistributions.HazardLink,%20Distributions.Discrete}})
- [`Statistics.mean`](#Statistics.mean-Tuple{Union{ModifiedDistributions.Modified{<:Any,%20<:Union{Function,%20Real,%20ModifiedDistributions.PiecewiseEffect,%20ModifiedDistributions._Opened},%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous},%20ModifiedDistributions.Tilted,%20ModifiedDistributions.TimeThinned}})
- [`Statistics.mean`](#Statistics.mean-Tuple{ModifiedDistributions.Affine})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.Modified{<:Any,%20<:AbstractVector,%20<:ModifiedDistributions.HazardLink,%20Distributions.Discrete},%20Real})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.Modified{<:Any,%20<:ModifiedDistributions.PiecewiseEffect,%20ModifiedDistributions.HazardLink{typeof(log),%20typeof(exp)},%20Distributions.Continuous},%20Real})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.TimeThinned,%20Real})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.Modified{<:Any,%20<:Real,%20ModifiedDistributions.HazardLink{typeof(identity),%20typeof(identity)},%20Distributions.Continuous},%20Real})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.Tilted,%20Real})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.Weighted,%20Real})
- [`Statistics.quantile`](#Statistics.quantile-Tuple{ModifiedDistributions.Modified{D,%20<:Real,%20ModifiedDistributions.HazardLink{typeof(log),%20typeof(exp)},%20Distributions.Continuous}%20where%20D,%20Real})
- [`Statistics.var`](#Statistics.var-Tuple{ModifiedDistributions.Affine})
- [`Statistics.var`](#Statistics.var-Tuple{ModifiedDistributions.Modified{<:Any,%20<:AbstractVector,%20<:ModifiedDistributions.HazardLink,%20Distributions.Discrete}})
- [`Statistics.var`](#Statistics.var-Tuple{Union{ModifiedDistributions.Modified{<:Any,%20<:Union{Function,%20Real,%20ModifiedDistributions.PiecewiseEffect,%20ModifiedDistributions._Opened},%20<:ModifiedDistributions.HazardLink,%20Distributions.Continuous},%20ModifiedDistributions.Tilted,%20ModifiedDistributions.TimeThinned}})
- [`StatsAPI.loglikelihood`](#StatsAPI.loglikelihood-Tuple{ModifiedDistributions.Weighted,%20NamedTuple{(:value,%20:weight)}})
- [`StatsAPI.loglikelihood`](#StatsAPI.loglikelihood-Tuple{ModifiedDistributions.Weighted,%20NamedTuple{(:values,%20:weights)}})
- [`StatsAPI.loglikelihood`](#StatsAPI.loglikelihood-Tuple{Union{Distributions.Product{<:Distributions.ValueSupport,%20<:ModifiedDistributions.Weighted,%20<:AbstractVector{<:ModifiedDistributions.Weighted}},%20Distributions.ProductDistribution{1,%200,%20<:AbstractVector{<:ModifiedDistributions.Weighted}}},%20NamedTuple{(:values,%20:weights)}})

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

Distributions.ccdf

```julia
ccdf(
    d::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the complementary cumulative distribution function.

See also: [`logccdf`](/lib/internals#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.ccdf

```julia
ccdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the complementary cumulative distribution on the discrete per-bin path.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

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

Distributions.cdf

```julia
cdf(
    d::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the cumulative distribution function.

See also: [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`logcdf`](/lib/internals#Distributions.logcdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.cdf

```julia
cdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the cumulative distribution function on the discrete per-bin path.

See also: [`logcdf`](/lib/internals#Distributions.logcdf-Tuple{ModifiedDistributions.Affine,%20Real})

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

Distributions.invlogccdf

```julia
invlogccdf(
    d::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D,
    lp::Real
) -> Any

```

Compute the inverse log complementary cumulative distribution function on the proportional-hazards path (`log S*(t) = θ log S(t)`).

See also: [`logccdf`](/lib/internals#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.invlogccdf

```julia
invlogccdf(
    d::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous},
    lp::Real
) -> Any

```

Compute the inverse log complementary cumulative distribution function on the additive-hazards path by bracketing `logccdf`.

See also: [`logccdf`](/lib/internals#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.invlogccdf

```julia
invlogccdf(
    d::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Modified{<:Any, <:Real, <:ModifiedDistributions.HazardLink, Distributions.Continuous}},
    lp::Real
) -> Any

```

Compute the inverse log complementary cumulative distribution function on the numeric cumulative-hazard path by bracketing `logccdf`.

See also: [`logccdf`](/lib/internals#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.invlogccdf

```julia
invlogccdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    lp::Real
) -> Any

```

Compute the inverse log complementary cumulative distribution function on the discrete per-bin reporting-hazard path.

See also: [`logccdf`](/lib/internals#Distributions.logccdf-Tuple{ModifiedDistributions.Affine,%20Real})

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

Distributions.logccdf

```julia
logccdf(
    d::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D,
    x::Real
) -> Any

```

Compute the log survival function on the proportional-hazards path.

See also: [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logccdf

```julia
logccdf(
    d::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the log survival function on the additive-hazards path.

See also: [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logccdf

```julia
logccdf(
    d::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Modified{<:Any, <:Real, <:ModifiedDistributions.HazardLink, Distributions.Continuous}},
    x::Real
) -> Any

```

Compute the log survival function on the numeric cumulative-hazard path.

See also: [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logccdf

```julia
logccdf(
    d::ModifiedDistributions.Modified{<:Any, <:ModifiedDistributions.PiecewiseEffect, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the log survival function on the piecewise-constant proportional-hazards path.

See also: [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logccdf

```julia
logccdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the log complementary cumulative distribution on the discrete per-bin path.

See also: [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real})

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

Distributions.logcdf

```julia
logcdf(
    d::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logcdf

```julia
logcdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the log cumulative distribution on the discrete per-bin path.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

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

StatsAPI.loglikelihood

```julia
loglikelihood(
    d::Union{Distributions.Product{<:Distributions.ValueSupport, <:ModifiedDistributions.Weighted, <:AbstractVector{<:ModifiedDistributions.Weighted}}, Distributions.ProductDistribution{1, 0, <:AbstractVector{<:ModifiedDistributions.Weighted}}},
    obs::NamedTuple{(:values, :weights)}
) -> Any

```

Compute log-likelihood for a product of [`Weighted`](/lib/public#ModifiedDistributions.Weighted) components (a `Product`, or a `ProductDistribution` when the supports are mixed) with joint observations.

Handles joint observations as NamedTuple: `(values = [...], weights = [...])`.

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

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

Distributions.logpdf

```julia
logpdf(
    d::Union{Distributions.Product{<:Distributions.ValueSupport, <:ModifiedDistributions.Weighted, <:AbstractVector{<:ModifiedDistributions.Weighted}}, Distributions.ProductDistribution{1, 0, <:AbstractVector{<:ModifiedDistributions.Weighted}}},
    obs::NamedTuple{(:values, :weights)}
) -> Any

```

Efficient vectorised log-probability computation for a product of [`Weighted`](/lib/public#ModifiedDistributions.Weighted) components with joint observations.

The product may be a `Product` (all components share one value support) or a `ProductDistribution` (mixed supports, e.g. `product_distribution(weight.([Normal(), Poisson(2.0)]))`).

Handles joint observations and weight stacking. Expected format: `(values = [...], weights = [...])`.

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logpdf

```julia
logpdf(
    d::Union{Distributions.Product{<:Distributions.ValueSupport, <:ModifiedDistributions.Weighted, <:AbstractVector{<:ModifiedDistributions.Weighted}}, Distributions.ProductDistribution{1, 0, <:AbstractVector{<:ModifiedDistributions.Weighted}}},
    x::AbstractVector{<:Real}
) -> Any

```

Efficient vectorised log-probability computation for a product of [`Weighted`](/lib/public#ModifiedDistributions.Weighted) components (a `Product`, or a `ProductDistribution` when the supports are mixed) with vector observations.

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logpdf

```julia
logpdf(
    d::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D,
    x::Real
) -> Any

```

Compute the log probability density on the proportional-hazards path.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logpdf

```julia
logpdf(
    d::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the log probability density on the additive-hazards path.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logpdf

```julia
logpdf(
    d::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Modified{<:Any, <:Real, <:ModifiedDistributions.HazardLink, Distributions.Continuous}},
    x::Real
) -> Any

```

Compute the log probability density on the numeric cumulative-hazard path.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logpdf

```julia
logpdf(
    d::ModifiedDistributions.Modified{<:Any, <:ModifiedDistributions.PiecewiseEffect, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the log probability density on the piecewise-constant proportional-hazards path.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`ccdf`](/lib/internals#Distributions.ccdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.logpdf

```julia
logpdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the log probability mass on the discrete per-bin path.

It is `-Inf` for effects that give a hazard outside 0 to 1, so that a sampler can move away from them. The other functions of such a law throw a `DomainError`.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real})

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

Distributions.logpdf

```julia
logpdf(
    d::ModifiedDistributions.ConditionedOn{<:Any, <:Any, <:Any, Distributions.Univariate},
    x::Real
) -> Any

```

Compute the log probability density, `logpdf(dist, x) - log(prob)` where the condition holds and `-Inf` elsewhere. It needs `prob`.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real})

Statistics.mean

```julia
mean(d::ModifiedDistributions.Affine) -> Any

```

Compute the mean via the affine transform of the inner mean.

See also: [`var`](/lib/internals#Statistics.var-Tuple{ModifiedDistributions.Affine})

Statistics.mean

```julia
mean(
    d::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Tilted, ModifiedDistributions.TimeThinned}
) -> Any

```

Compute the mean by numeric integration, given that the event happens.

See also: [`var`](/lib/internals#Statistics.var-Tuple{ModifiedDistributions.Affine})

Statistics.mean

```julia
mean(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}
) -> Any

```

Compute the mean from the reconstructed PMF.

See also: [`var`](/lib/internals#Statistics.var-Tuple{ModifiedDistributions.Affine})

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

Distributions.pdf

```julia
pdf(
    d::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the probability density function.

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

Distributions.pdf

```julia
pdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the probability mass at `x` on the discrete per-bin reporting-hazard path. A value between two support points has none.

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real}), [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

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

Distributions.pdf

```julia
pdf(
    d::ModifiedDistributions.ConditionedOn{<:Any, <:Any, <:Any, Distributions.Univariate},
    x::Real
) -> Any

```

Compute the probability density function.

See also: [`logpdf`](/lib/internals#Distributions.logpdf-Tuple{ModifiedDistributions.Affine,%20Real})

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

Statistics.quantile

```julia
quantile(
    d::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D,
    p::Real
) -> Any

```

Compute the quantile by closed-form inversion of the modified survival.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real}), `invlogccdf`

Statistics.quantile

```julia
quantile(
    d::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous},
    p::Real
) -> Any

```

Compute the quantile by monotone bisection of the modified CDF.

A non-negative additive effect only speeds events up, so the modified quantile sits between the support minimum and the base quantile. A negative additive effect widens the law and can leave it defective (its cdf converges below one); when the requested `p` exceeds the total mass the quantile is undefined and this throws a `DomainError`.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

Statistics.quantile

```julia
quantile(
    d::ModifiedDistributions.Modified{<:Any, <:ModifiedDistributions.PiecewiseEffect, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous},
    p::Real
) -> Any

```

Compute the quantile by exact segment-wise inversion of the piecewise-constant cumulative hazard (see `invlogccdf`).

A trailing zero multiplier (as [`gate`](/lib/public#ModifiedDistributions.gate) builds) can leave the law defective (sub-stochastic); when the requested `p` exceeds the total mass the quantile is undefined and this throws a `DomainError`.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

Statistics.quantile

```julia
quantile(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    q::Real
) -> Any

```

Compute the quantile on the discrete per-bin reporting-hazard path: the first support point the cdf reaches `q` at.

See also: [`cdf`](/lib/internals#Distributions.cdf-Tuple{ModifiedDistributions.Affine,%20Real})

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

Base.rand

```julia
rand(
    rng::Random.AbstractRNG,
    d::ModifiedDistributions.Weighted
) -> Any

```

Generate a random sample (delegates to underlying distribution).

See also: [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

Base.rand

```julia
rand(
    rng::Random.AbstractRNG,
    d::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D
) -> Any

```

Generate a random sample by hazard inversion of the modified survival.

See also: `invlogccdf`, [`quantile`](/lib/internals#Statistics.quantile-Tuple{ModifiedDistributions.Affine,%20Real})

Base.rand

```julia
rand(
    rng::Random.AbstractRNG,
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}
) -> Any

```

Generate a random sample by inversion of the reconstructed PMF.

See also: [`pdf`](/lib/internals#Distributions.pdf-Tuple{ModifiedDistributions.Affine,%20Real}), `invlogccdf`

Statistics.var

```julia
var(d::ModifiedDistributions.Affine) -> Any

```

Compute the variance via the affine transform of the inner variance.

See also: [`mean`](/lib/internals#Statistics.mean-Tuple{ModifiedDistributions.Affine})

Statistics.var

```julia
var(
    d::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect, ModifiedDistributions._Opened}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Tilted, ModifiedDistributions.TimeThinned}
) -> Any

```

Compute the variance by numeric integration, given that the event happens.

See also: [`mean`](/lib/internals#Statistics.mean-Tuple{ModifiedDistributions.Affine})

Statistics.var

```julia
var(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}
) -> Any

```

Compute the variance from the reconstructed PMF.

See also: [`mean`](/lib/internals#Statistics.mean-Tuple{ModifiedDistributions.Affine})
