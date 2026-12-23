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
- [`Distributions.ccdf`](#Distributions.ccdf)
- [`Distributions.cdf`](#Distributions.cdf)
- [`Distributions.invlogccdf`](#Distributions.invlogccdf)
- [`Distributions.logccdf`](#Distributions.logccdf)
- [`Distributions.logcdf`](#Distributions.logcdf)
- [`Distributions.logpdf`](#Distributions.logpdf)
- [`Distributions.pdf`](#Distributions.pdf)
- [`Statistics.mean`](#Statistics.mean)
- [`Statistics.quantile`](#Statistics.quantile)
- [`Statistics.var`](#Statistics.var)
- [`StatsAPI.loglikelihood`](#StatsAPI.loglikelihood)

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

See also: [`cdf`](/lib/internals#Distributions.cdf), [`logccdf`](/lib/internals#Distributions.logccdf)

```julia
ccdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the complementary cumulative distribution function for a vector of observations, per point (a single batched inner call when available).

See also: [`ccdf`](/lib/internals#Distributions.ccdf)

```julia
ccdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Compute the complementary cumulative distribution function (delegates to underlying distribution).

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
ccdf(
    d::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect}, <:ModifiedDistributions.HazardLink, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the complementary cumulative distribution function.

See also: [`logccdf`](/lib/internals#Distributions.logccdf)

```julia
ccdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the complementary cumulative distribution on the discrete per-bin path.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
ccdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the complementary cumulative distribution function by integrating the tilted density over the upper tail, so the far tail keeps its relative precision.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
ccdf(d::ModifiedDistributions.TimeThinned, x::Real) -> Any

```

Compute the complementary cumulative distribution function: the mass of the event not being observed plus the observed mass after `x`, the latter integrated over the upper tail.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
ccdf(d::UnivariateDistribution, x::Real)
```

The complementary cumulative function evaluated at `x`, i.e. `1 - cdf(d, x)`.

```julia
ccdf(d::ConvolvedDistributions.Convolved, x::Real) -> Any

```

Compute the complementary cumulative distribution function.

It is `1 - cdf(d, x)`. For a defective law that counts the mass that never occurs as the event `X = Inf`, so `ccdf(d, Inf)` is `1 - occurrence_probability(d)` and not zero; the survival conditional on occurrence is `1 - cdf(d, x) / occurrence_probability(d)`. See [`occurrence_probability`](/lib/public#ConvolvedDistributions.occurrence_probability-Tuple{ModifiedDistributions.Modified}).

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
ccdf(d::ConvolvedDistributions.Difference, z::Real) -> Any

```

Compute the complementary cumulative distribution function.

It is `1 - cdf(d, x)`. For a defective law that counts the mass that never occurs as the event `X = Inf`, so `ccdf(d, Inf)` is `1 - occurrence_probability(d)` and not zero; the survival conditional on occurrence is `1 - cdf(d, x) / occurrence_probability(d)`. See [`occurrence_probability`](/lib/public#ConvolvedDistributions.occurrence_probability-Tuple{ModifiedDistributions.Modified}).

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
ccdf(d::ConvolvedDistributions.Product, z::Real) -> Any

```

Compute the complementary cumulative distribution function.

It is `1 - cdf(d, x)`. For a defective law that counts the mass that never occurs as the event `X = Inf`, so `ccdf(d, Inf)` is `1 - occurrence_probability(d)` and not zero; the survival conditional on occurrence is `1 - cdf(d, x) / occurrence_probability(d)`. See [`occurrence_probability`](/lib/public#ConvolvedDistributions.occurrence_probability-Tuple{ModifiedDistributions.Modified}).

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
ccdf(d::ConvolvedDistributions.Ratio, z::Real) -> Any

```

Compute the complementary cumulative distribution function.

It is `1 - cdf(d, x)`. For a defective law that counts the mass that never occurs as the event `X = Inf`, so `ccdf(d, Inf)` is `1 - occurrence_probability(d)` and not zero; the survival conditional on occurrence is `1 - cdf(d, x) / occurrence_probability(d)`. See [`occurrence_probability`](/lib/public#ConvolvedDistributions.occurrence_probability-Tuple{ModifiedDistributions.Modified}).

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
ccdf(d::ConvolvedDistributions.Compound, z::Real) -> Any

```

Compute the complementary cumulative distribution function.

It is `1 - cdf(d, x)`. For a defective law that counts the mass that never occurs as the event `X = Inf`, so `ccdf(d, Inf)` is `1 - occurrence_probability(d)` and not zero; the survival conditional on occurrence is `1 - cdf(d, x) / occurrence_probability(d)`. See [`occurrence_probability`](/lib/public#ConvolvedDistributions.occurrence_probability-Tuple{ModifiedDistributions.Modified}).

See also: [`cdf`](/lib/internals#Distributions.cdf)

Distributions.cdf

```julia
cdf(d::ModifiedDistributions.Affine, y::Real) -> Any

```

Compute the cumulative distribution function.

See also: [`logcdf`](/lib/internals#Distributions.logcdf), [`quantile`](/lib/internals#Statistics.quantile)

```julia
cdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the cumulative distribution function for a vector of observations, per point (a single batched inner call when available).

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
cdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Compute the cumulative distribution function (delegates to underlying distribution).

See also: [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
cdf(
    d::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect}, <:ModifiedDistributions.HazardLink, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the cumulative distribution function.

See also: [`ccdf`](/lib/internals#Distributions.ccdf), [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
cdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the cumulative distribution function on the discrete per-bin path.

See also: [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
cdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the cumulative distribution function by numeric integration of the tilted density.

See also: [`quantile`](/lib/internals#Statistics.quantile)

```julia
cdf(d::ModifiedDistributions.TimeThinned, x::Real) -> Any

```

Compute the cumulative distribution function by numeric integration. It reaches the mass, not one, as `x` grows.

See also: [`quantile`](/lib/internals#Statistics.quantile)

```julia
cdf(d::UnivariateDistribution, x::Real)
```

Evaluate the cumulative probability at `x`.

See also [`ccdf`](/lib/internals#Distributions.ccdf), [`logcdf`](/lib/internals#Distributions.logcdf), and [`logccdf`](/lib/internals#Distributions.logccdf).

```julia
cdf(d::ConvolvedDistributions.Convolved, x::Real) -> Any

```

Compute the cumulative distribution function.

Routes through [`convolved_cdf`](@ref) analytical fast path where a component pair collapses (`d1 + d2` names a distribution) or a component-specific method exists, otherwise AD-safe numeric quadrature. Any number of components is handled uniformly – there is no separate two-component-only path.

See also: [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
cdf(
    d::ConvolvedDistributions.Convolved,
    x::AbstractVector{<:Real}
) -> Any

```

Compute the CDF for a vector of evaluation points, analytically where [`convolved_cdf`](@ref) has an exact route, otherwise by quadrature.

Each numeric point is integrated as in the scalar method. The components' quantiles, which place the quadrature panels, are found once for the batch.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
cdf(d::ConvolvedDistributions.Difference, z::Real) -> Any

```

Compute the cumulative distribution function.

Uses the analytic `Normal`-`Normal` difference where it applies, otherwise AD-safe numeric quadrature of $\int F_X(z + y) f_Y(y)\,\mathrm{d}y$.

See also: [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
cdf(d::ConvolvedDistributions.Product, z::Real) -> Any

```

Compute the cumulative distribution function.

Uses the analytic `LogNormal`-`LogNormal` product where it applies, otherwise AD-safe numeric quadrature of $\int F_X(z / y) f_Y(y)\,\mathrm{d}y$ in its survival form $F_Y(u) - \int \bar{F}_X(z / y) f_Y(y)\,\mathrm{d}y$, which stays accurate when `Y`'s density diverges at zero (shape below one).

See also: [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
cdf(d::ConvolvedDistributions.Ratio, z::Real) -> Any

```

Compute the cumulative distribution function.

Uses the analytic ratio where one applies, otherwise AD-safe numeric quadrature split into the `Y > 0` / `Y < 0` branches (see the `Ratio` docstring's _Density and CDF computation_ section).

See also: [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
cdf(d::ConvolvedDistributions.Compound, z::Real) -> Any

```

Compute the cumulative distribution function.

Uses the analytic thinning closed form where one applies, otherwise the exact lattice recursion (`Discrete`-typed) or the exact mixture of `n`-fold closed forms (`Continuous`-typed); see the `Compound` docstring's _Density and CDF computation_ section. Carries the atom at zero: `cdf(d, 0) == pdf(count, 0)`.

See also: [`logcdf`](/lib/internals#Distributions.logcdf)

Distributions.invlogccdf

```julia
invlogccdf(d::ModifiedDistributions.Affine, lp::Real) -> Any

```

Compute the inverse log complementary cumulative distribution function.

See also: [`logccdf`](/lib/internals#Distributions.logccdf), [`quantile`](/lib/internals#Statistics.quantile)

```julia
invlogccdf(
    d::ModifiedDistributions.Weighted,
    lp::Real
) -> Any

```

Compute the log-survival quantile (delegates to the underlying distribution).

See also: [`cdf`](/lib/internals#Distributions.cdf), `invlogccdf`

```julia
invlogccdf(
    d::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D,
    lp::Real
) -> Any

```

Compute the inverse log complementary cumulative distribution function on the proportional-hazards path (`log S*(t) = θ log S(t)`).

See also: [`logccdf`](/lib/internals#Distributions.logccdf), [`quantile`](/lib/internals#Statistics.quantile)

```julia
invlogccdf(
    d::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous},
    lp::Real
) -> Any

```

Compute the inverse log complementary cumulative distribution function on the additive-hazards path by bracketing `logccdf`.

See also: [`logccdf`](/lib/internals#Distributions.logccdf), [`quantile`](/lib/internals#Statistics.quantile)

```julia
invlogccdf(
    d::Union{ModifiedDistributions.Modified{<:Any, <:Function, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Modified{<:Any, <:Real, <:ModifiedDistributions.HazardLink, Distributions.Continuous}},
    lp::Real
) -> Any

```

Compute the inverse log complementary cumulative distribution function on the numeric cumulative-hazard path by bracketing `logccdf`.

See also: [`logccdf`](/lib/internals#Distributions.logccdf), [`quantile`](/lib/internals#Statistics.quantile)

```julia
invlogccdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    lp::Real
) -> Any

```

Compute the inverse log complementary cumulative distribution function on the discrete per-bin reporting-hazard path.

See also: [`logccdf`](/lib/internals#Distributions.logccdf)

```julia
invlogccdf(d::ModifiedDistributions.Tilted, lp::Real) -> Any

```

Compute the inverse log complementary cumulative distribution function.

See also: [`quantile`](/lib/internals#Statistics.quantile), [`logccdf`](/lib/internals#Distributions.logccdf)

```julia
invlogccdf(
    d::ModifiedDistributions.TimeThinned,
    lp::Real
) -> Any

```

Compute the inverse log complementary cumulative distribution function.

See also: [`quantile`](/lib/internals#Statistics.quantile), [`logccdf`](/lib/internals#Distributions.logccdf)

```julia
invlogccdf(d::UnivariateDistribution, lp::Real)
```

The (generalized) inverse function of [`logccdf`](/lib/internals#Distributions.logccdf).

For a given `lp ≤ 0`, `invlogccdf(d, lp)` is the smallest value `x` in the support of `d` for which `logccdf(d, x) ≤ lp`.

Distributions.logccdf

```julia
logccdf(d::ModifiedDistributions.Affine, y::Real) -> Any

```

Compute the log complementary cumulative distribution function.

See also: [`ccdf`](/lib/internals#Distributions.ccdf)

```julia
logccdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the log complementary cumulative distribution function for a vector of observations, per point (a single batched inner call when available).

See also: [`logccdf`](/lib/internals#Distributions.logccdf)

```julia
logccdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Compute the log complementary cumulative distribution function (delegates to underlying distribution).

See also: [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
logccdf(
    d::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D,
    x::Real
) -> Any

```

Compute the log survival function on the proportional-hazards path.

See also: [`ccdf`](/lib/internals#Distributions.ccdf), [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
logccdf(
    d::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the log survival function on the additive-hazards path.

See also: [`ccdf`](/lib/internals#Distributions.ccdf), [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
logccdf(
    d::Union{ModifiedDistributions.Modified{<:Any, <:Function, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Modified{<:Any, <:Real, <:ModifiedDistributions.HazardLink, Distributions.Continuous}},
    x::Real
) -> Any

```

Compute the log survival function on the numeric cumulative-hazard path.

See also: [`ccdf`](/lib/internals#Distributions.ccdf), [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
logccdf(
    d::ModifiedDistributions.Modified{<:Any, <:ModifiedDistributions.PiecewiseEffect, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the log survival function on the piecewise-constant proportional-hazards path.

See also: [`ccdf`](/lib/internals#Distributions.ccdf), [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
logccdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the log complementary cumulative distribution on the discrete per-bin path.

See also: [`ccdf`](/lib/internals#Distributions.ccdf)

```julia
logccdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the log complementary cumulative distribution function.

See also: [`ccdf`](/lib/internals#Distributions.ccdf)

```julia
logccdf(
    d::ModifiedDistributions.TimeThinned,
    x::Real
) -> Any

```

Compute the log complementary cumulative distribution function.

See also: [`ccdf`](/lib/internals#Distributions.ccdf)

```julia
logccdf(d::UnivariateDistribution, x::Real)
```

The logarithm of the complementary cumulative function values evaluated at x, i.e. `log(ccdf(x))`.

Distributions.logcdf

```julia
logcdf(d::ModifiedDistributions.Affine, y::Real) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
logcdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the log cumulative distribution function for a vector of observations, per point (a single batched inner call when available).

See also: [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
logcdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Compute the log cumulative distribution function (delegates to underlying distribution).

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
logcdf(
    d::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect}, <:ModifiedDistributions.HazardLink, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
logcdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the log cumulative distribution on the discrete per-bin path.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
logcdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
logcdf(d::ModifiedDistributions.TimeThinned, x::Real) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
logcdf(d::UnivariateDistribution, x::Real)
```

The logarithm of the cumulative function value(s) evaluated at `x`, i.e. `log(cdf(x))`.

```julia
logcdf(d::ConvolvedDistributions.Convolved, x::Real) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
logcdf(d::ConvolvedDistributions.Difference, z::Real) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
logcdf(d::ConvolvedDistributions.Product, z::Real) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
logcdf(d::ConvolvedDistributions.Ratio, z::Real) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
logcdf(d::ConvolvedDistributions.Compound, z::Real) -> Any

```

Compute the log cumulative distribution function.

See also: [`cdf`](/lib/internals#Distributions.cdf)

StatsAPI.loglikelihood

```julia
loglikelihood(model::StatisticalModel)
loglikelihood(model::StatisticalModel, observation)
```

Return the log-likelihood of the model.

With an `observation` argument, return the contribution of `observation` to the log-likelihood of `model`.

If `observation` is a `Colon`, return a vector of each observation's contribution to the log-likelihood of the model. In other words, this is the vector of the pointwise log-likelihood contributions.

In general, `sum(loglikehood(model, :)) == loglikelihood(model)`.

Distributions.logpdf

```julia
logpdf(d::ModifiedDistributions.Affine, y::Real) -> Any

```

Compute the log probability density function via change of variables. For a continuous inner distribution this includes the log-Jacobian `-log(scale)`. For an inner law on a lattice the mass moves without it, and a point off the rescaled lattice has no mass.

See also: [`pdf`](/lib/internals#Distributions.pdf), [`cdf`](/lib/internals#Distributions.cdf)

```julia
logpdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the log probability density for a vector of observations, per point.

The whole transformed batch reaches the inner distribution in one call when it provides a batched `logpdf`. A vector observation on a modifier is per-point (a vector result), unlike the `Product{<:Weighted}` joint-scalar convention.

See also: [`pdf`](/lib/internals#Distributions.pdf)

```julia
logpdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Return the weighted log-probability for scalar observations.

See also: [`pdf`](/lib/internals#Distributions.pdf)

```julia
logpdf(
    d::ModifiedDistributions.Weighted,
    x::AbstractVector{<:Real}
) -> Any

```

Return the weighted log-probability for a vector of observations, per point.

The whole batch reaches the base distribution in one `logpdf` call when it provides a batched implementation, then the weight applies elementwise with the scalar missing/zero-weight sentinel semantics (`-Inf` per point, AD-safe promoted eltype). A vector observation on a single `Weighted` is per-point (a vector result), unlike the `Product{<:Weighted}` joint-scalar convention.

See also: [`pdf`](/lib/internals#Distributions.pdf)

```julia
logpdf(
    d::ModifiedDistributions.Weighted,
    obs::NamedTuple{(:value, :weight)}
) -> Any

```

Return the weighted log-probability for joint observations as NamedTuple.

Combines constructor weight with observation weight via multiplication. Expected format: `(value = x, weight = w)`.

See also: [`pdf`](/lib/internals#Distributions.pdf)

```julia
logpdf(
    d::Union{Distributions.Product{<:Distributions.ValueSupport, <:ModifiedDistributions.Weighted, <:AbstractVector{<:ModifiedDistributions.Weighted}}, Distributions.ProductDistribution{1, 0, <:AbstractVector{<:ModifiedDistributions.Weighted}}},
    obs::NamedTuple{(:values, :weights)}
) -> Any

```

Efficient vectorised log-probability computation for a product of [`Weighted`](/lib/public#ModifiedDistributions.Weighted) components with joint observations.

The product may be a `Product` (all components share one value support) or a `ProductDistribution` (mixed supports, e.g. `product_distribution(weight.([Normal(), Poisson(2.0)]))`).

Handles joint observations and weight stacking. Expected format: `(values = [...], weights = [...])`.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
logpdf(
    d::Union{Distributions.Product{<:Distributions.ValueSupport, <:ModifiedDistributions.Weighted, <:AbstractVector{<:ModifiedDistributions.Weighted}}, Distributions.ProductDistribution{1, 0, <:AbstractVector{<:ModifiedDistributions.Weighted}}},
    x::AbstractVector{<:Real}
) -> Any

```

Efficient vectorised log-probability computation for a product of [`Weighted`](/lib/public#ModifiedDistributions.Weighted) components (a `Product`, or a `ProductDistribution` when the supports are mixed) with vector observations.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
logpdf(
    d::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D,
    x::Real
) -> Any

```

Compute the log probability density on the proportional-hazards path.

See also: [`pdf`](/lib/internals#Distributions.pdf), [`ccdf`](/lib/internals#Distributions.ccdf)

```julia
logpdf(
    d::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the log probability density on the additive-hazards path.

See also: [`pdf`](/lib/internals#Distributions.pdf), [`ccdf`](/lib/internals#Distributions.ccdf)

```julia
logpdf(
    d::Union{ModifiedDistributions.Modified{<:Any, <:Function, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Modified{<:Any, <:Real, <:ModifiedDistributions.HazardLink, Distributions.Continuous}},
    x::Real
) -> Any

```

Compute the log probability density on the numeric cumulative-hazard path.

See also: [`pdf`](/lib/internals#Distributions.pdf), [`ccdf`](/lib/internals#Distributions.ccdf)

```julia
logpdf(
    d::ModifiedDistributions.Modified{<:Any, <:ModifiedDistributions.PiecewiseEffect, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the log probability density on the piecewise-constant proportional-hazards path.

See also: [`pdf`](/lib/internals#Distributions.pdf), [`ccdf`](/lib/internals#Distributions.ccdf)

```julia
logpdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the log probability mass on the discrete per-bin path.

It is `-Inf` for effects that give a hazard outside 0 to 1, so that a sampler can move away from them. The other functions of such a law throw a `DomainError`.

See also: [`pdf`](/lib/internals#Distributions.pdf)

```julia
logpdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the log probability density, `logpdf(dist, x) + rate * x - logmgf`.

See also: [`pdf`](/lib/internals#Distributions.pdf)

```julia
logpdf(d::ModifiedDistributions.TimeThinned, x::Real) -> Any

```

Compute the log probability density, `log(p(x)) + logpdf(dist, x)`.

See also: [`pdf`](/lib/internals#Distributions.pdf)

```julia
logpdf(
    d::ModifiedDistributions.ConditionedOn{<:Any, <:Any, <:Any, Distributions.Univariate},
    x::Real
) -> Any

```

Compute the log probability density, `logpdf(dist, x) - log(prob)` where the condition holds and `-Inf` elsewhere. It needs `prob`.

See also: [`pdf`](/lib/internals#Distributions.pdf)

```julia
logpdf(d::Distribution{ArrayLikeVariate{N}}, x::AbstractArray{<:Real,N}) where {N}
```

Evaluate the logarithm of the probability density function of `d` at `x`.

This function checks if the size of `x` is compatible with distribution `d`. This check can be disabled by using `@inbounds`.

**Implementation**

Instead of `logpdf` one should implement `_logpdf(d, x)` which does not have to check the size of `x`.

See also: [`pdf`](/lib/internals#Distributions.pdf), [`gradlogpdf`](@ref).

```julia
logpdf(d::Distribution{ArrayLikeVariate{N}}, x) where {N}
```

Evaluate the logarithm of the probability density function of `d` at every element in a collection `x`.

This function checks for every element of `x` if its size is compatible with distribution `d`. This check can be disabled by using `@inbounds`.

Here, `x` can be
- an array of dimension `> N` with `size(x)[1:N] == size(d)`, or

- an array of arrays `xi` of dimension `N` with `size(xi) == size(d)`.

```julia
logpdf(d::UnivariateDistribution, x::Real)
```

Evaluate the logarithm of probability density (mass) at `x`.

See also: [`pdf`](/lib/internals#Distributions.pdf).

```julia
logpdf(d::Union{UnivariateMixture, MultivariateMixture}, x)
```

Evaluate the logarithm of the (mixed) probability density function over `x`. Here, `x` can be a single sample or an array of multiple samples.

```julia
logpdf(d::ConvolvedDistributions.Convolved, x::Real) -> Any

```

Compute the log probability density function.

See also: [`pdf`](/lib/internals#Distributions.pdf), [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
logpdf(
    d::ConvolvedDistributions.Convolved,
    x::AbstractVector{<:Real}
) -> Any

```

Compute log densities for a vector of points, analytically where [`convolved_logpdf`](@ref) has an exact route, otherwise as the log of the batched [`pdf`](/lib/internals#Distributions.pdf).

See also: [`logpdf`](/lib/internals#Distributions.logpdf), [`pdf`](/lib/internals#Distributions.pdf)

```julia
logpdf(d::ConvolvedDistributions.Difference, z::Real) -> Any

```

Compute the log probability density function.

See also: [`pdf`](/lib/internals#Distributions.pdf), [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
logpdf(d::ConvolvedDistributions.Product, z::Real) -> Any

```

Compute the log probability density function.

See also: [`pdf`](/lib/internals#Distributions.pdf), [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
logpdf(d::ConvolvedDistributions.Ratio, z::Real) -> Any

```

Compute the log probability density function.

See also: [`pdf`](/lib/internals#Distributions.pdf), [`logcdf`](/lib/internals#Distributions.logcdf)

```julia
logpdf(d::ConvolvedDistributions.Compound, z::Real) -> Any

```

Compute the log probability density (or mass) function.

See also: [`pdf`](/lib/internals#Distributions.pdf), [`logcdf`](/lib/internals#Distributions.logcdf)

Statistics.mean

```julia
mean(d::ModifiedDistributions.Affine) -> Any

```

Compute the mean via the affine transform of the inner mean.

See also: [`var`](/lib/internals#Statistics.var)

```julia
mean(
    d::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Tilted, ModifiedDistributions.TimeThinned}
) -> Any

```

Compute the mean by numeric integration, given that the event happens.

See also: [`var`](/lib/internals#Statistics.var)

```julia
mean(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}
) -> Any

```

Compute the mean from the reconstructed PMF.

See also: [`var`](/lib/internals#Statistics.var)

```julia
mean(itr)
```

Compute the mean of all elements in a collection.

>
> If `itr` contains `NaN` or [`missing`](@ref) values, the result is also `NaN` or `missing` (`missing` takes precedence if array contains both). Use the [`skipmissing`](@ref) function to omit `missing` entries and compute the mean of non-missing values.
>

**Examples**

```julia
julia> using Statistics

julia> mean(1:20)
10.5

julia> mean([1, missing, 3])
missing

julia> mean(skipmissing([1, missing, 3]))
2.0
```

```julia
mean(f, itr)
```

Apply the function `f` to each element of collection `itr` and take the mean.

```julia
julia> using Statistics

julia> mean(√, [1, 2, 3])
1.3820881233139908

julia> mean([√1, √2, √3])
1.3820881233139908
```

```julia
mean(f, A::AbstractArray; dims)
```

Apply the function `f` to each element of array `A` and take the mean over dimensions `dims`.

>
> This method requires at least Julia 1.3.
>

```julia
julia> using Statistics

julia> mean(√, [1, 2, 3])
1.3820881233139908

julia> mean([√1, √2, √3])
1.3820881233139908

julia> mean(√, [1 2 3; 4 5 6], dims=2)
2×1 Matrix{Float64}:
 1.3820881233139908
 2.2285192400943226
```

```julia
mean(A::AbstractArray; dims)
```

Compute the mean of an array over the given dimensions.

>
> `mean` for empty arrays requires at least Julia 1.1.
>

**Examples**

```julia
julia> using Statistics

julia> A = [1 2; 3 4]
2×2 Matrix{Int64}:
 1  2
 3  4

julia> mean(A, dims=1)
1×2 Matrix{Float64}:
 2.0  3.0

julia> mean(A, dims=2)
2×1 Matrix{Float64}:
 1.5
 3.5
```

```julia
mean(d::UnivariateDistribution)
```

Compute the expectation.

```julia
mean(d::MultivariateDistribution)
```

Compute the mean vector of distribution `d`.

```julia
mean(d::MatrixDistribution)
```

Return the mean matrix of `d`.

```julia
mean(d::Union{UnivariateMixture, MultivariateMixture})
```

Compute the overall mean (expectation).

```julia
mean(d::ConvolvedDistributions.Convolved) -> Any

```

Mean of the convolution: the exact sum of the component means.

A [`Convolved`](@ref) is a sum of independent components, so the mean is $\sum_i \mathbb{E}[X_i]$. Each component must provide an analytic `mean`; a component without one errors (there is no numeric fallback).

See also: [`var`](/lib/internals#Statistics.var), [`std`](@ref)

```julia
mean(d::ConvolvedDistributions.Difference) -> Any

```

Mean of the difference: the difference of the component means, $\mathbb{E}[X] - \mathbb{E}[Y]$.

See also: [`var`](/lib/internals#Statistics.var), [`std`](@ref)

```julia
mean(d::ConvolvedDistributions.Product) -> Any

```

Mean of the product: the product of the component means, $\mathbb{E}[X]\,\mathbb{E}[Y]$ (exact under independence).

See also: [`var`](/lib/internals#Statistics.var), [`std`](@ref)

```julia
mean(d::ConvolvedDistributions.Ratio) -> Any

```

Mean of the ratio, delegating to the analytic ratio distribution's own mean (`NaN` for the zero-mean `Normal`/`Normal` pair, since its ratio is `Cauchy`). Throws an `ArgumentError` naming the component families when no analytic ratio exists: `E[X / Y] = E[X] E[1/Y]` needs an inverse moment of the denominator, which is not generally available.

See also: [`var`](/lib/internals#Statistics.var), [`std`](@ref)

```julia
mean(d::ConvolvedDistributions.Compound) -> Any

```

Mean of the random sum, `mean(count) * mean(summand)` by the law of total expectation (Wald's identity). Exact; no quadrature.

See also: [`var`](/lib/internals#Statistics.var), [`std`](@ref)

Distributions.pdf

```julia
pdf(d::ModifiedDistributions.Affine, y::Real) -> Any

```

Compute the probability density function.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
pdf(
    d::ModifiedDistributions.Affine,
    y::AbstractVector{<:Real}
) -> Any

```

Compute the probability density for a vector of observations, per point (one batched inner call through the vector [`logpdf`](/lib/internals#Distributions.logpdf)).

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
pdf(d::ModifiedDistributions.Weighted, x::Real) -> Any

```

Return the probability density from the underlying distribution (unweighted).

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
pdf(
    d::ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect}, <:ModifiedDistributions.HazardLink, Distributions.Continuous},
    x::Real
) -> Any

```

Compute the probability density function.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
pdf(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    x::Real
) -> Any

```

Compute the probability mass at `x` on the discrete per-bin reporting-hazard path. A value between two support points has none.

See also: [`logpdf`](/lib/internals#Distributions.logpdf), [`cdf`](/lib/internals#Distributions.cdf)

```julia
pdf(d::ModifiedDistributions.Tilted, x::Real) -> Any

```

Compute the probability density function.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
pdf(d::ModifiedDistributions.TimeThinned, x::Real) -> Any

```

Compute the probability density function.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
pdf(
    d::ModifiedDistributions.ConditionedOn{<:Any, <:Any, <:Any, Distributions.Univariate},
    x::Real
) -> Any

```

Compute the probability density function.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
pdf(d::Distribution{ArrayLikeVariate{N}}, x::AbstractArray{<:Real,N}) where {N}
```

Evaluate the probability density function of `d` at `x`.

This function checks if the size of `x` is compatible with distribution `d`. This check can be disabled by using `@inbounds`.

**Implementation**

Instead of `pdf` one should implement `_pdf(d, x)` which does not have to check the size of `x`. However, since the default definition of `pdf(d, x)` falls back to `logpdf(d, x)` usually it is sufficient to implement `logpdf`.

See also: [`logpdf`](/lib/internals#Distributions.logpdf).

```julia
pdf(d::Distribution{ArrayLikeVariate{N}}, x) where {N}
```

Evaluate the probability density function of `d` at every element in a collection `x`.

This function checks for every element of `x` if its size is compatible with distribution `d`. This check can be disabled by using `@inbounds`.

Here, `x` can be
- an array of dimension `> N` with `size(x)[1:N] == size(d)`, or

- an array of arrays `xi` of dimension `N` with `size(xi) == size(d)`.

```julia
pdf(d::UnivariateDistribution, x::Real)
```

Evaluate the probability density (mass) at `x`.

See also: [`logpdf`](/lib/internals#Distributions.logpdf).

```julia
pdf(d::Union{UnivariateMixture, MultivariateMixture}, x)
```

Evaluate the (mixed) probability density function over `x`. Here, `x` can be a single sample or an array of multiple samples.

```julia
pdf(d::ConvolvedDistributions.Convolved, x::Real) -> Any

```

Compute the probability density function.

Routes through [`convolved_pdf`](@ref) analytical fast path where one applies, otherwise the AD-safe numeric density convolution $f_X(x) = \int f_R(x - t) f_C(t) \, dt$. Any number of components is handled uniformly.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
pdf(
    d::ConvolvedDistributions.Convolved,
    x::AbstractVector{<:Real}
) -> Any

```

Compute densities for a vector of points (see the batched [`cdf`](/lib/internals#Distributions.cdf) method for the analytic-vs-numeric routing).

See also: [`pdf`](/lib/internals#Distributions.pdf)

```julia
pdf(d::ConvolvedDistributions.Difference, z::Real) -> Any

```

Compute the probability density function.

Uses the exact analytic `Normal`-`Normal` density where it applies, otherwise the AD-safe numeric cross-correlation $f_Z(z) = \int f_X(z + y) f_Y(y)\,\mathrm{d}y$.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
pdf(d::ConvolvedDistributions.Product, z::Real) -> Any

```

Compute the probability density function.

Uses the exact analytic `LogNormal`-`LogNormal` density where it applies, otherwise the AD-safe numeric Mellin convolution $f_Z(z) = \int f_X(z / y) f_Y(y) \frac{\mathrm{d}y}{y}$.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
pdf(d::ConvolvedDistributions.Ratio, z::Real) -> Any

```

Compute the probability density function.

Uses the exact analytic ratio density where one applies, otherwise the AD-safe numeric quadrature $f_Z(z) = \int |y| f_X(z y) f_Y(y) \,\mathrm{d}y$.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

```julia
pdf(d::ConvolvedDistributions.Compound, z::Real) -> Any

```

Compute the probability density (or mass) function.

Uses the analytic thinning closed form where one applies, otherwise the exact lattice recursion (`Discrete`-typed, a probability mass) or the exact mixture $f_Z(z) = \sum_n \mathbb{P}(N = n) f_X^{*n}(z)$ of `n`-fold closed forms (`Continuous`-typed, a density for `z > 0`). By convention `pdf(d, 0)` of a `Continuous`-typed compound is the point mass $\mathbb{P}(N = 0)$; see the `Compound` docstring's _The atom at zero_ section.

See also: [`logpdf`](/lib/internals#Distributions.logpdf)

Statistics.quantile

```julia
quantile(d::ModifiedDistributions.Affine, p::Real) -> Any

```

Compute the quantile function (inverse CDF).

See also: [`cdf`](/lib/internals#Distributions.cdf), `invlogccdf`

```julia
quantile(d::ModifiedDistributions.Weighted, p::Real) -> Any

```

Compute the quantile function (delegates to underlying distribution).

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
quantile(
    d::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D,
    p::Real
) -> Any

```

Compute the quantile by closed-form inversion of the modified survival.

See also: [`cdf`](/lib/internals#Distributions.cdf), `invlogccdf`

```julia
quantile(
    d::ModifiedDistributions.Modified{<:Any, <:Real, ModifiedDistributions.HazardLink{typeof(identity), typeof(identity)}, Distributions.Continuous},
    p::Real
) -> Any

```

Compute the quantile by monotone bisection of the modified CDF.

A non-negative additive effect only speeds events up, so the modified quantile sits between the support minimum and the base quantile. A negative additive effect widens the law and can leave it defective (its cdf converges below one); when the requested `p` exceeds the total mass the quantile is undefined and this throws a `DomainError`.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
quantile(
    d::ModifiedDistributions.Modified{<:Any, <:ModifiedDistributions.PiecewiseEffect, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous},
    p::Real
) -> Any

```

Compute the quantile by exact segment-wise inversion of the piecewise-constant cumulative hazard (see `invlogccdf`).

A trailing zero multiplier (as [`gate`](/lib/public#ModifiedDistributions.gate) builds) can leave the law defective (sub-stochastic); when the requested `p` exceeds the total mass the quantile is undefined and this throws a `DomainError`.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
quantile(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete},
    q::Real
) -> Any

```

Compute the quantile on the discrete per-bin reporting-hazard path: the first support point the cdf reaches `q` at.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
quantile(d::ModifiedDistributions.Tilted, p::Real) -> Any

```

Compute the quantile by inverting the numeric `cdf`.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
quantile(
    d::ModifiedDistributions.TimeThinned,
    p::Real
) -> Any

```

Compute the quantile by inverting the numeric `cdf`. A level above the occurrence probability has no quantile and throws a `DomainError`.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
quantile(itr, p; sorted=false, alpha::Real=1.0, beta::Real=alpha)
```

Compute the quantile(s) of a collection `itr` at a specified probability or vector or tuple of probabilities `p` on the interval [0,1]. The keyword argument `sorted` indicates whether `itr` can be assumed to be sorted.

Samples quantile are defined by `Q(p) = (1-γ)*x[j] + γ*x[j+1]`, where `x[j]` is the j-th order statistic of `itr`, `j = floor(n*p + m)`, `m = alpha + p*(1 - alpha - beta)` and `γ = n*p + m - j`.

By default (`alpha = beta = 1`), quantiles are computed via linear interpolation between the points `((k-1)/(n-1), x[k])`, for `k = 1:n` where `n = length(itr)`. This corresponds to Definition 7 of Hyndman and Fan (1996), and is the same as the R and NumPy default.

The keyword arguments `alpha` and `beta` correspond to the same parameters in Hyndman and Fan, setting them to different values allows to calculate quantiles with any of the methods 4-9 defined in this paper:
- Def. 4: `alpha=0`, `beta=1`

- Def. 5: `alpha=0.5`, `beta=0.5` (MATLAB default)

- Def. 6: `alpha=0`, `beta=0` (Excel `PERCENTILE.EXC`, Python default, Stata `altdef`)

- Def. 7: `alpha=1`, `beta=1` (Julia, R and NumPy default, Excel `PERCENTILE` and `PERCENTILE.INC`, Python `'inclusive'`)

- Def. 8: `alpha=1/3`, `beta=1/3`

- Def. 9: `alpha=3/8`, `beta=3/8`

>
> An `ArgumentError` is thrown if `v` contains `NaN` or [`missing`](@ref) values. Use the [`skipmissing`](@ref) function to omit `missing` entries and compute the quantiles of non-missing values.
>

**References**
- Hyndman, R.J and Fan, Y. (1996) "Sample Quantiles in Statistical Packages", _The American Statistician_, Vol. 50, No. 4, pp. 361-365

- [Quantile on Wikipedia](https://en.wikipedia.org/wiki/Quantile) details the different quantile definitions

**Examples**

```julia
julia> using Statistics

julia> quantile(0:20, 0.5)
10.0

julia> quantile(0:20, [0.1, 0.5, 0.9])
3-element Vector{Float64}:
  2.0
 10.0
 18.0

julia> quantile(skipmissing([1, 10, missing]), 0.5)
5.5
```

```julia
quantile(f, v)
```

Apply the function `f` to each element of collection `v` and then compute the quantile(s) at a specified probability or vector or tuple of probabilities `p` on the interval [0,1].

```julia
julia> using Statistics

julia> quantile(√, [1, 3, 2], 0.3)
1.248528137423857

julia> quantile([√1, √3, √2], 0.3)
1.248528137423857

julia> quantile(√, [1, 3, 2], (0.3, 0.4, 0.5))
(1.248528137423857, 1.3313708498984762, 1.4142135623730951)

julia> quantile(.√[1, 3, 2], (0.3, 0.4, 0.5))
(1.248528137423857, 1.3313708498984762, 1.4142135623730951)
```

```julia
quantile(d::UnivariateDistribution, q::Real)
```

Evaluate the (generalized) inverse cumulative distribution function at `q`.

For a given `0 ≤ q ≤ 1`, `quantile(d, q)` is the smallest value `x` in the support of `d` for which `cdf(d, x) ≥ q`.

See also: [`cquantile`](@ref), [`invlogcdf`](@ref), and [`invlogccdf`](/lib/internals#Distributions.invlogccdf).

```julia
quantile(
    d::ConvolvedDistributions.Convolved,
    p::Real
) -> Any

```

Compute the quantile (inverse CDF) of the convolution.

Routes through [`convolved_quantile`](@ref) exact where the components collapse to a named distribution (e.g. `Normal`+`Normal`, equal-scale `Gamma`, equal-rate `Exponential`). A fold that gets stuck inverts its `cdf` with [`cdf_bracket_quantile`](@ref), for any number of components. A `Discrete`-typed convolution has an integer quantile.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
quantile(
    d::ConvolvedDistributions.Difference,
    p::Real
) -> Any

```

Compute the quantile (inverse CDF) of the difference.

Routes through [`difference_quantile`](@ref), so a registered analytic pair (currently `Normal`-`Normal`) is answered exactly. Any other pair falls through to the `NumericSolver` arm, which inverts the `cdf` in core.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
quantile(d::ConvolvedDistributions.Product, p::Real) -> Any

```

Compute the quantile (inverse CDF) of the product.

Routes through [`product_quantile`](@ref), so a registered analytic pair (currently `LogNormal`*`LogNormal`) is answered exactly. Any other pair falls through to the `NumericSolver` arm, which inverts the `cdf` in core.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
quantile(d::ConvolvedDistributions.Ratio, p::Real) -> Any

```

Compute the quantile (inverse CDF) of the ratio.

Routes through [`ratio_quantile`](@ref), so a registered analytic pair (currently `Normal`/`Normal` with both means zero, `Gamma`/`Gamma` and `Chisq`/`Chisq`) is answered exactly. Any other pair falls through to the `NumericSolver` arm, which inverts the `cdf` in core.

See also: [`cdf`](/lib/internals#Distributions.cdf)

```julia
quantile(d::ConvolvedDistributions.Compound, p::Real) -> Any

```

Compute the quantile (inverse CDF) of the random sum.

Routes through [`compound_quantile`](@ref), so a registered analytic pair (the Bernoulli-thinning identities) is answered exactly. A `Continuous`-typed compound with no closed form falls through to the `NumericSolver` arm, which inverts the `cdf` in core and returns exactly `0` for `p <= pdf(count, 0)`, the atom's share of the mass.

See also: [`cdf`](/lib/internals#Distributions.cdf)

Base.rand

```julia
rand(
    rng::Random.AbstractRNG,
    d::ModifiedDistributions.Affine
) -> Any

```

Generate a random sample by transforming an inner draw.

See also: [`quantile`](/lib/internals#Statistics.quantile)

```julia
rand(
    rng::Random.AbstractRNG,
    d::ModifiedDistributions.Weighted
) -> Any

```

Generate a random sample (delegates to underlying distribution).

See also: [`quantile`](/lib/internals#Statistics.quantile)

```julia
rand(
    rng::Random.AbstractRNG,
    d::ModifiedDistributions.Modified{D, <:Real, ModifiedDistributions.HazardLink{typeof(log), typeof(exp)}, Distributions.Continuous} where D
) -> Any

```

Generate a random sample by hazard inversion of the modified survival.

See also: `invlogccdf`, [`quantile`](/lib/internals#Statistics.quantile)

```julia
rand(
    rng::Random.AbstractRNG,
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}
) -> Any

```

Generate a random sample by inversion of the reconstructed PMF.

See also: [`pdf`](/lib/internals#Distributions.pdf), `invlogccdf`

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

See also: [`mean`](/lib/internals#Statistics.mean)

```julia
var(
    d::Union{ModifiedDistributions.Modified{<:Any, <:Union{Function, Real, ModifiedDistributions.PiecewiseEffect}, <:ModifiedDistributions.HazardLink, Distributions.Continuous}, ModifiedDistributions.Tilted, ModifiedDistributions.TimeThinned}
) -> Any

```

Compute the variance by numeric integration, given that the event happens.

See also: [`mean`](/lib/internals#Statistics.mean)

```julia
var(
    d::ModifiedDistributions.Modified{<:Any, <:AbstractVector, <:ModifiedDistributions.HazardLink, Distributions.Discrete}
) -> Any

```

Compute the variance from the reconstructed PMF.

See also: [`mean`](/lib/internals#Statistics.mean)

```julia
var(itr; corrected::Bool=true, mean=nothing[, dims])
```

Compute the sample variance of collection `itr`.

The algorithm returns an estimator of the generative distribution's variance under the assumption that each entry of `itr` is a sample drawn from the same unknown distribution, with the samples uncorrelated. For arrays, this computation is equivalent to calculating `sum(abs2.(itr .- mean(itr))) / (length(itr) - 1)`. If `corrected` is `true`, then the sum is scaled with `n-1`, whereas the sum is scaled with `n` if `corrected` is `false` where `n` is the number of elements in `itr`.

If `itr` is an `AbstractArray`, `dims` can be provided to compute the variance over dimensions.

A pre-computed `mean` may be provided. When `dims` is specified, `mean` must be an array with the same shape as `mean(itr, dims=dims)` (additional trailing singleton dimensions are allowed).

>
> If array contains `NaN` or [`missing`](@ref) values, the result is also `NaN` or `missing` (`missing` takes precedence if array contains both). Use the [`skipmissing`](@ref) function to omit `missing` entries and compute the variance of non-missing values.
>

```julia
var(d::UnivariateDistribution)
```

Compute the variance. (A generic std is provided as `std(d) = sqrt(var(d))`)

```julia
var(d::MultivariateDistribution)
```

Compute the vector of element-wise variances for distribution `d`.

```julia
var(d::MatrixDistribution)
```

Compute the matrix of element-wise variances for distribution `d`.

```julia
var(d::UnivariateMixture)
```

Compute the overall variance (only for `UnivariateMixture`).

```julia
var(d::ConvolvedDistributions.Convolved) -> Any

```

Variance of the convolution: the exact sum of the component variances.

Independence makes the variance additive, $\sum_i \mathrm{Var}[X_i]$. As for [`mean`](/lib/internals#Statistics.mean), each component must provide an analytic `var` or the call errors.

See also: [`mean`](/lib/internals#Statistics.mean), [`std`](@ref)

```julia
var(d::ConvolvedDistributions.Difference) -> Any

```

Variance of the difference: the sum of the component variances, $\mathrm{Var}[X] + \mathrm{Var}[Y]$ (independence makes the variance additive even though the means subtract).

See also: [`mean`](/lib/internals#Statistics.mean), [`std`](@ref)

```julia
var(d::ConvolvedDistributions.Product) -> Any

```

Variance of the product: $\mathbb{E}[X^2]\mathbb{E}[Y^2] - (\mathbb{E}[X]\mathbb{E}[Y])^2$ with $\mathbb{E}[W^2] = \mathrm{Var}[W] + \mathbb{E}[W]^2$, exact under independence.

See also: [`mean`](/lib/internals#Statistics.mean), [`std`](@ref)

```julia
var(d::ConvolvedDistributions.Ratio) -> Any

```

Variance of the ratio, delegating to the analytic ratio distribution's own variance. See [`mean`](/lib/internals#Statistics.mean) for when this throws.

See also: [`mean`](/lib/internals#Statistics.mean), [`std`](@ref)

```julia
var(d::ConvolvedDistributions.Compound) -> Any

```

Variance of the random sum, `mean(count) * var(summand) + var(count) * mean(summand)^2` by the law of total variance. Exact; no quadrature.

See also: [`mean`](/lib/internals#Statistics.mean), [`std`](@ref)
