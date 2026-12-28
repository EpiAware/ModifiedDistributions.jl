@doc raw"""
    ModifiedDistributions

Unary modifiers that wrap one univariate distribution (either a
`Distributions.UnivariateDistribution` or any object implementing the
univariate interface): an affine transform ([`affine`](@ref)), a likelihood
weight ([`weight`](@ref)), a hazard modification ([`modify`](@ref)), an
exponential tilt ([`tilt`](@ref)), a condition on an event
([`conditioned_on`](@ref)), and forward-series transforms ([`thin`](@ref) /
[`cumulative`](@ref)).
Adds methods for the generic [`get_dist`](@ref) unwrap
protocol owned by ConvolvedDistributions.

When ComposedDistributions.jl is loaded, a package extension additionally lets
the modifier verbs apply across a composed `Sequential` chain by modifying the
univariate scalar the chain observes (its convolved total).

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = LogNormal(1.5, 0.5)
ad = affine(d; scale = 2.0, shift = 1.0)
get_dist(ad) === d

# output

true
```
"""
module ModifiedDistributions

using Random: AbstractRNG, randexp
using LogExpFunctions: logistic, logit, log1mexp, logaddexp
using PrecompileTools: @compile_workload, @setup_workload
using QuadGK: cachedrule
# Docstring-template machinery used by src/docstrings.jl (imports are
# centralised here per the kit's import-centralisation gate).
using DocStringExtensions: @template, DOCSTRING, EXPORTS, IMPORTS, TYPEDEF,
    TYPEDFIELDS, TYPEDSIGNATURES

# Functions we extend (for method extension). `std`/`median`/`mode`/`skewness`/
# `kurtosis`/`entropy` are extended by qualified name in Affine.jl, Weighted.jl
# and Transformed.jl, so they are not imported here.
import Distributions: params, insupport, pdf, logpdf, cdf, logcdf,
    ccdf, logccdf, quantile, invlogccdf, mean, var, sampler,
    loglikelihood, MixtureModel, OrderStatistic, JointOrderStatistics
# Base functions we extend that are re-exported by Distributions.
import Base: minimum, maximum
# Types and constructors we use without extension.
using Distributions: Distributions, Distribution, Beta, Gamma, Exponential,
    LogNormal, Normal, Uniform,
    VariateForm, Univariate, Multivariate, Continuous,
    Discrete, ValueSupport, Product, product_distribution, Categorical
import EpiAwareADTools: logpdf_ad_safe, map_params, pdf_ad_safe
# The shared generics (`get_dist`, `occurrence_probability`) are owned by
# ConvolvedDistributions; this package adds methods for its wrappers and
# re-exports the names. `get_dist_recursive` needs no method here, so it is
# imported from ConvolvedDistributions.
import ConvolvedDistributions: density_breaks, density_scale, get_dist,
    has_weight, mixture_parts, occurrence_probability, panel_points
using ConvolvedDistributions: Convolved, ExponentiallyTilted,
    cdf_bracket_quantile, get_dist_recursive, root_with_derivatives
using EpiAwareADTools: primal, primal_distribution, forward_differentiated,
    nondifferentiable,
    quantile_ad_safe, cdf_ad_safe, logcdf_ad_safe, ccdf_ad_safe,
    logccdf_ad_safe, safe_partype

# Register the standard EpiAware docstring conventions before any
# docstrings are defined (see src/docstrings.jl).
include("docstrings.jl")

# Exported user-facing constructors. The wrapper types (`Affine`, `Weighted`,
# `Transformed`) are marked public (see public.jl) rather than exported.
# `affine`: a deterministic scale + shift of a distribution.
export affine
# `weight`: a likelihood weight applied to `logpdf`.
export weight
# Forward-series transforms: `series_transform` is the generic verb and
# `cumulative` its running-sum specialisation, both transparent to the law;
# `thin` also makes the law defective (mass = the thinning probability).
# `series_transform` is not called `transform`, which DataFrames exports.
export series_transform, thin, cumulative
# `modify`: a hazard modification through a link (proportional or additive).
export modify
# `tilt`: an exponentially tilted continuous law, density ∝ pdf(d, t)
# exp(rate t).
export tilt
# `conditioned_on`: the law of a distribution given an event, drawn by
# rejection.
export conditioned_on
# `piecewise_effect`: a piecewise-constant proportional-hazards multiplier,
# closed-form under the log link; `gate` its finite-window special case,
# producing a deliberately defective law.
export piecewise_effect, gate
# The queryable sub-stochastic-law surface: the mass a `modify`d law holds,
# and whether any is missing.
export occurrence_probability, is_defective
# The effective intensity of a `thin` node's factor: `effective_intensity`
# scales it by a composed tree's reach and surviving-competitor mass (needs
# ComposedDistributions.jl loaded to descend a non-empty path).
export effective_intensity
# The shared generic this package extends (owned by ConvolvedDistributions,
# re-exported here).
export get_dist

# Abstract type hierarchy for the modifier leaves. Included first so every
# concrete wrapper type can subtype `AbstractModifiedDistribution`.
include("interface.jl")

include("opened.jl")
include("Affine.jl")
include("Weighted.jl")
include("Transformed.jl")
include("Modified.jl")
include("point_masses.jl")
include("Tilted.jl")
include("TimeThinned.jl")
include("PiecewiseThin.jl")
include("quadrature.jl")
include("panel_points.jl")
include("ConditionedOn.jl")
include("censored.jl")
include("density_breaks.jl")
include("density_shape.jl")
include("outer_weight.jl")
# Discrete-time reporting-hazard vector helpers reused by the discrete
# Modified path; included after Modified.jl defines the link types.
include("reporting_hazard.jl")
# After every wrapper type exists.
include("map_params.jl")
include("ad_safe.jl")
include("get_dist.jl")

# Public field accessors for the modifier payloads (get_scale/get_shift,
# get_weight, get_effect/get_link, get_op/get_factor). Included after the
# wrapper types they read (see accessors.jl).
include("accessors.jl")
include("show.jl")

# Public interface-conformance harness (a public submodule).
include("TestUtils.jl")

# Public API - types that are part of the public interface but not exported.
include("public.jl")

include("precompile.jl")

end # module ModifiedDistributions
