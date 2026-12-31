# PACKAGE-OWNED — the AD-fixture registry implementing the EpiAwarePackageTools
# `ADRegistry` contract: scenarios (each with a ForwardDiff reference), a
# backend list, and broken/skip bookkeeping. The shared harness (driven from
# `test/ad/setup.jl`) consumes these. The scenarios are the package's modifier
# log densities (`affine`, `weight`, `modify`, `thin`/`cumulative` and nested
# stacks of them); the reference gradient is ForwardDiff.
module ADFixtures

# `__precompile__(false)` skips the precompile cache so the Mooncake load chain
# does not break the build on CI. Negligible cost — this module is only loaded
# by the AD test suite.
__precompile__(false)

using ModifiedDistributions
import Distributions
using Distributions: Beta, Binomial, DiscreteNonParametric, Exponential,
    Gamma, LogNormal, MixtureModel, NegativeBinomial, Normal, Uniform, Weibull,
    ccdf, cdf, censored, invlogccdf, logccdf, logcdf, loglikelihood, logpdf,
    mean, pdf, quantile, truncated, var
# Loading ComposedDistributions activates the package's
# ModifiedDistributionsComposedDistributionsExt extension, whose collapse of a
# `Sequential` chain to its observed convolved total is exercised below.
using ComposedDistributions: compete, event, resolve, sequential,
    set_extra_leaf_params
# ConvolvedDistributions is a dependency of ModifiedDistributions; its
# AD-safe Modified survival and primal window reconstruction are exercised
# below.
using ConvolvedDistributions: convolved, logmass, mass
using CensoredDistributions: primary_censored, interval_censored
using EpiAwareADTools: cdf_ad_safe, logpdf_ad_safe, pdf_ad_safe,
    truncated_ad_safe
using LogExpFunctions: logit
# Loading SurvivalDistributions activates the package's hazard-family extension.
using SurvivalDistributions: cumhazard, hazard, loghazard
using ADTypes: AutoForwardDiff, AutoReverseDiff, AutoMooncake,
    AutoMooncakeForward, AutoEnzyme
using DifferentiationInterface: DifferentiationInterface, Constant
import DifferentiationInterfaceTest as DIT
import ForwardDiff, ReverseDiff, Mooncake, Enzyme

# Minimal duck-typed leaves (no `Distributions` supertype) matching
# `Uniform(a, b)` and `Exponential(1 / rate)`: the modifiers differentiate
# through leaves that only provide the scalar distribution functions.
struct _DuckUniform{T <: Real}
    a::T
    b::T
end
Distributions.minimum(d::_DuckUniform) = d.a
Distributions.maximum(d::_DuckUniform) = d.b
Distributions.params(d::_DuckUniform) = (d.a, d.b)
function Distributions.pdf(d::_DuckUniform, x::Real)
    return (d.a <= x <= d.b) ? inv(d.b - d.a) : zero(float(x))
end
function Distributions.logpdf(d::_DuckUniform, x::Real)
    return (d.a <= x <= d.b) ? -log(d.b - d.a) : oftype(float(x), -Inf)
end
function Distributions.cdf(d::_DuckUniform, x::Real)
    x <= d.a && return zero(float(x))
    x >= d.b && return one(float(x))
    return (x - d.a) / (d.b - d.a)
end
Distributions.logcdf(d::_DuckUniform, x::Real) = log(Distributions.cdf(d, x))
Distributions.ccdf(d::_DuckUniform, x::Real) = 1 - Distributions.cdf(d, x)
Distributions.logccdf(d::_DuckUniform, x::Real) = log(Distributions.ccdf(d, x))
function Distributions.quantile(d::_DuckUniform, q::Real)
    return d.a + q * (d.b - d.a)
end

struct _DuckExp{T <: Real}
    rate::T
end
Distributions.minimum(::_DuckExp) = 0.0
Distributions.maximum(::_DuckExp) = Inf
Distributions.params(d::_DuckExp) = (d.rate,)
function Distributions.pdf(d::_DuckExp, x::Real)
    return x >= 0 ? d.rate * exp(-d.rate * x) : zero(float(x))
end
function Distributions.logpdf(d::_DuckExp, x::Real)
    return x >= 0 ? log(d.rate) - d.rate * x : oftype(float(x), -Inf)
end
function Distributions.cdf(d::_DuckExp, x::Real)
    return x <= 0 ? zero(float(x)) : -expm1(-d.rate * x)
end
Distributions.logcdf(d::_DuckExp, x::Real) = log(Distributions.cdf(d, x))
function Distributions.ccdf(d::_DuckExp, x::Real)
    return x <= 0 ? one(float(x)) : exp(-d.rate * x)
end
function Distributions.logccdf(d::_DuckExp, x::Real)
    return x <= 0 ? zero(float(x)) : -d.rate * x
end
function Distributions.quantile(d::_DuckExp, q::Real)
    return -log1p(-q) / d.rate
end

const _FIXED_BREAKS = [1.0, 3.0]
const _FIXED_EFFECTS = fill(0.1, 5)

export scenarios, backends, broken_scenario_names,
    backend_broken_scenarios, backend_skip_scenarios,
    reference_function_overrides, replay_points

# ForwardDiff reference gradient for a scenario function. Data travels as a
# `Constant` context rather than a closure capture, so the differentiated
# function holds no active fields (faster, more portable across backends).
function _reference(f, θ, contexts)
    return DifferentiationInterface.gradient(
        f, AutoForwardDiff(), θ, contexts...
    )
end

# Sum `f(θ, xs[i], ns[i])` over records with a plain loop. Strict Enzyme
# rejects a closure that holds constant data next to active parameters, so `f`
# takes each record as arguments and captures nothing. The two columns are
# named rather than splatted: Julia does not specialise on `cols...`, and the
# dynamic calls would swamp the gradient being timed.
function _sum_records(f, θ, xs, ns)
    acc = f(θ, xs[1], ns[1])
    for i in 2:length(xs)
        acc += f(θ, xs[i], ns[i])
    end
    return acc
end

@doc raw"""
    scenarios(; with_reference = false, category = :marginal)

The AD gradient scenarios. Each is a `DIT.Scenario{:gradient, :out}` whose
`res1` carries a ForwardDiff reference when `with_reference = true`. Covers
the `affine` change-of-variables logpdf (gradient through the inner delay
params, the scale, and the shift), the `weight` count/aggregated-data
likelihood (scalar, `Product{Weighted}` vector, and observation-time weight
forms), the `modify` hazard logpdf on both links (log and identity; gradient
through the inner params and the effect), the `thin`/`cumulative`/generic
`series_transform` forward transforms (`thin` scales the inner logpdf by its
probability; the others delegate to it), a nested `weight`-over-`affine`
stack (gradients through both wrappers at once), the `modify` discrete per-bin
reporting-hazard logpdf (logit link, gradient through the effect vector), the `modify` numeric
cumulative-hazard logpdf (QuadGK quadrature, gradient through the inner
params and a clamped additive effect), the ComposedDistributions extension
(`thin` and `weight` of a `Sequential` chain, collapsing to the observed
convolved total via the numeric quadrature), and the ConvolvedDistributions
extension (`cdf` of a `convolved` delay with a `modify` component, exercising both
`primal_distribution` and the AD-safe `Modified` survival family).
"""
function scenarios(; with_reference::Bool = false, category::Symbol = :marginal)
    out = DIT.Scenario{:gradient, :out}[]

    function _push!(name, f, θ₀, contexts)
        res1 = with_reference ? _reference(f, θ₀, contexts) : nothing
        # Prepare at the real parameter point with the real data contexts; DIT's
        # `zero(x)` default would build e.g. `LogNormal(0, 0)` and trip a domain
        # assertion.
        prep_args = (; x = θ₀, contexts = contexts)
        return push!(
            out,
            res1 === nothing ?
                DIT.Scenario{:gradient, :out}(
                    f, θ₀, contexts...; prep_args = prep_args, name = name
                ) :
                DIT.Scenario{:gradient, :out}(
                    f, θ₀, contexts...;
                    res1 = res1, prep_args = prep_args, name = name
                )
        )
    end

    # Affine transform. The change-of-variables logpdf is
    # `logpdf(inner, (y - shift) / scale) - log(scale)`, so the gradient flows
    # through the inner delay params (θ[1], θ[2]) AND the affine scale (θ[3])
    # and shift (θ[4]). Distributions are written as literals rather than
    # captured `Type`s so Enzyme forward differentiates cleanly.
    obs_aff = [2.0, 3.5, 5.0, 7.0]
    _push!(
        "Affine LogNormal scale+shift logpdf",
        (
            θ,
            obs
        ) -> sum(
            x -> logpdf(
                affine(LogNormal(θ[1], θ[2]); scale = θ[3], shift = θ[4]), x
            ),
            obs
        ),
        [1.0, 0.5, 2.0, 1.0], (Constant(obs_aff),)
    )

    # The first point is exactly where the shifted law starts, whose density has
    # to come without a `NaN` derivative. A smaller shape has a corner there.
    _push!(
        "Affine, thinned and hazard-modified pdf from the start of the law",
        (θ, obs) -> sum(obs) do x
            d = affine(Gamma(θ[1], θ[2]); scale = θ[3], shift = θ[4])
            pdf(d, x) + pdf(thin(d, 0.4), x) + pdf(modify(d, 0.3), x)
        end,
        [3.0, 1.5, 2.0, 1.0], (Constant([1.0, 3.5]),)
    )

    # What a quadrature reads at the start of a delay: zero for the first law,
    # and not for the second.
    _push!(
        "AD-safe densities at the start of a modified and a thinned law",
        (θ, x) -> begin
            empty = modify(Gamma(2.0, θ[1]), t -> θ[2] * t / (1 + t))
            full = thin(modify(Exponential(θ[1]), θ[2]), θ[3])
            pdf_ad_safe(empty, x) + pdf_ad_safe(full, x) +
                logpdf_ad_safe(full, x)
        end,
        [1.5, 0.4, 0.7], (Constant(0.0),)
    )

    # A sum integrates each part of a mixture inside a wrapper on its own.
    _push!(
        "Shifted, thinned and tilted mixture in a convolution pdf",
        (θ, x) -> begin
            mixture = MixtureModel(
                [Gamma(θ[1], 1.0), Gamma(6.0, θ[2])], [0.3, 0.7]
            )
            delay = Gamma(2.0, 1.5)
            moved = thin(affine(mixture; scale = θ[3], shift = θ[4]), 0.4)
            pdf(convolved(moved, delay), x) +
                pdf(convolved(tilt(mixture, θ[5]), delay), x)
        end,
        [2.0, 0.5, 1.5, 0.5, -0.1], (Constant(8.0),)
    )

    # Weighted scalar logpdf: a count/aggregated-data likelihood term
    # `n * logpdf(dist, x)`. The count is an inactive `Constant` context; the
    # gradient flows through the delay parameters only. `obs` is shared with
    # the transparent forward-transform scenarios below.
    obs = [0.5, 1.2, 2.5, 3.8, 5.1]
    counts = [3.0, 1.0, 4.0, 2.0, 5.0]
    _push!(
        "Weighted LogNormal scalar logpdf",
        (
            θ,
            obs,
            cts
        ) -> _sum_records(
            (θ, x, n) -> logpdf(weight(LogNormal(θ[1], θ[2]), n), x),
            θ, obs, cts
        ),
        [1.0, 0.75], (Constant(obs), Constant(counts))
    )

    # Product{Weighted} vector logpdf via `weight(dist, counts::Vector)`, which
    # builds a `Product` of `Weighted` and routes the vector observation through
    # `_logpdf_product`. Counts are the (inactive) constructor weights; the
    # gradient is w.r.t. the shared delay params.
    _push!(
        "Product{Weighted} LogNormal vector logpdf",
        (θ, obs, cts) -> logpdf(weight(LogNormal(θ[1], θ[2]), cts), obs),
        [1.0, 0.75], (Constant(obs), Constant(counts))
    )

    # Modified proportional-hazards (log-link) logpdf:
    # `β + logpdf(base, x) + (exp(β) - 1) * logccdf(base, x)`, so the gradient
    # flows through the inner delay params (θ[1], θ[2]) AND the hazard effect
    # (θ[3]). The distribution is written as a literal so Enzyme differentiates
    # cleanly.
    obs_mod = [0.8, 1.6, 2.4, 4.0]
    _push!(
        "Modified LogNormal log-link logpdf",
        (
            θ,
            obs
        ) -> sum(
            x -> logpdf(modify(LogNormal(θ[1], θ[2]), θ[3]), x),
            obs
        ),
        [1.0, 0.5, 0.4], (Constant(obs_mod),)
    )

    # Modified additive-hazards (identity-link) logpdf:
    # `log(f(x) + β S(x)) - β (x - m)` via `logaddexp` with the accrual from
    # the support minimum `m`, so the gradient flows through the inner delay
    # params (θ[1], θ[2]) AND the additive effect. The effect is `exp(θ[3])`
    # (a positive transform), so the constructor's non-negativity check
    # cannot trip during finite perturbations of θ.
    _push!(
        "Modified LogNormal identity-link logpdf",
        (
            θ,
            obs
        ) -> sum(
            x -> logpdf(
                modify(LogNormal(θ[1], θ[2]), exp(θ[3]); link = identity),
                x
            ),
            obs
        ),
        [1.0, 0.5, -0.9], (Constant(obs_mod),)
    )
    # An effect of zero, where a fit often starts. The base hazard is constant,
    # so the gradient is the same from either side of zero.
    _push!(
        "Modified Exponential identity-link logpdf at zero effect",
        (θ, obs) -> sum(
            x -> logpdf(modify(Exponential(θ[1]), θ[2]; link = identity), x),
            obs
        ),
        [2.0, 0.0], (Constant(obs_mod),)
    )

    # Modified discrete per-bin reporting-hazard logpdf (logit link): the
    # whole PMF -> hazard -> logit-effect -> PMF map (`reporting_hazard.jl`)
    # is AD-safe vector arithmetic, so the gradient flows through the per-bin
    # effect vector θ. The base PMF is inactive `Constant` data. Mirrors
    # `test/Modified.jl`'s ad hoc ForwardDiff-only check.
    disc_base = DiscreteNonParametric(collect(0:4), fill(0.2, 5))
    obs_disc = [0.0, 1.0, 2.0, 3.0, 4.0]
    _push!(
        "Modified discrete logit-link per-bin logpdf",
        (
            θ,
            base,
            obs
        ) -> begin
            d = modify(base, θ; link = logit)
            return sum(x -> logpdf(d, x), obs)
        end,
        [0.1, 0.2, -0.1, 0.3, 0.0],
        (Constant(disc_base), Constant(obs_disc))
    )

    # Modified numeric cumulative-hazard logpdf (QuadGK quadrature): a
    # constant *callable* additive effect forces the numeric path (a scalar
    # effect under `identity` would take the closed form instead), and the
    # negative effect clamps the hazard. The hazard is clamped to zero below
    # about 6, where the log density is `-Inf`, so the observations sit above
    # it and the cumulative hazard still integrates across the clamped band.
    base_quad = LogNormal(1.5, 0.5)
    obs_quad = [7.0, 8.0, 10.0]
    _push!(
        "Modified numeric quadrature clamped additive LogNormal logpdf",
        (
            θ,
            base,
            obs
        ) -> sum(
            x -> logpdf(modify(base, _ -> θ[1]; link = identity), x), obs
        ),
        [-0.4], (Constant(base_quad), Constant(obs_quad))
    )

    # Clamped additive LogNormal with differentiated base parameters (μ, σ)
    # and negative effect β: closed-form path (obs strictly inside active band).
    obs_clamped_ln = [4.5, 5.5, 6.5]
    _push!(
        "Modified clamped additive LogNormal base and effect logpdf",
        (
            θ,
            obs
        ) -> sum(
            x -> logpdf(
                modify(LogNormal(θ[1], θ[2]), θ[3]; link = identity),
                x
            ),
            obs
        ),
        [1.5, 0.5, -0.3], (Constant(obs_clamped_ln),)
    )

    # Clamped additive LogNormal with differentiated base parameters (μ, σ)
    # and negative callable effect: exercises numeric quadrature with
    # differentiated base parameters under clamping across all backends.
    _push!(
        "Modified numeric quadrature clamped additive LogNormal base " *
            "and effect logpdf",
        (
            θ,
            obs
        ) -> sum(
            x -> logpdf(
                modify(LogNormal(θ[1], θ[2]), _ -> θ[3]; link = identity),
                x
            ),
            obs
        ),
        [1.5, 0.5, -0.3], (Constant(obs_clamped_ln),)
    )

    # Query-point and support-minimum Leibniz boundary derivatives on the
    # numeric quadrature path across all backends (guarding against `iszero`
    # dropping reverse-mode derivatives wrt `x` or `m`).
    _push!(
        "Modified numeric quadrature clamped additive LogNormal query logccdf",
        (
            θ,
            base
        ) -> logccdf(modify(base, _ -> -0.3; link = identity), θ[1]),
        [4.5], (Constant(base_quad),)
    )
    _push!(
        "Modified numeric quadrature clamped additive Uniform " *
            "lower-bound logccdf",
        θ -> logccdf(
            modify(Uniform(θ[1], 5.0), _ -> -0.3; link = identity), 2.5
        ),
        [0.5], ()
    )

    # Transformed thin logpdf: a thinned law is defective, so its `logpdf` is
    # `log(p) + logpdf(inner)` and the gradient flows through the inner delay
    # params. The thin factor is data (a literal), not a differentiated
    # parameter, since `thin` validates p ∈ [0, 1].
    _push!(
        "Transformed thin LogNormal logpdf",
        (
            θ,
            obs
        ) -> sum(
            x -> logpdf(thin(LogNormal(θ[1], θ[2]), 0.3), x), obs
        ),
        [1.0, 0.75], (Constant(obs),)
    )

    # Transformed cumulative logpdf: the same transparent delegation with the
    # running-sum op carried for a downstream count series.
    _push!(
        "Transformed cumulative LogNormal logpdf",
        (
            θ,
            obs
        ) -> sum(
            x -> logpdf(cumulative(LogNormal(θ[1], θ[2])), x), obs
        ),
        [1.0, 0.75], (Constant(obs),)
    )

    # Transformed series_transform logpdf: the generic forward-op escape
    # hatch (any `series -> series` callable) is the same transparent
    # delegation as `thin`/`cumulative`, so the gradient flows through the
    # inner delay params only. The op itself is data (a plain closure over
    # no differentiated state), not a differentiated parameter.
    _push!(
        "Transformed series_transform LogNormal logpdf",
        (
            θ,
            obs
        ) -> sum(
            x -> logpdf(
                series_transform(LogNormal(θ[1], θ[2]), s -> 0.5 .* s), x
            ),
            obs
        ),
        [1.0, 0.75], (Constant(obs),)
    )

    # Weighted observation-time weight path: the constructor weight is
    # `missing`, so the joint observation `(value = x, weight = w)` supplies
    # the weight. The weights are inactive `Constant` data; the gradient
    # flows through the inner delay params only.
    _push!(
        "Weighted LogNormal observation-time weight logpdf",
        (
            θ,
            obs,
            cts
        ) -> _sum_records(
            (θ, x, n) -> logpdf(
                weight(LogNormal(θ[1], θ[2])), (value = x, weight = n)
            ),
            θ, obs, cts
        ),
        [1.0, 0.75], (Constant(obs), Constant(counts))
    )

    # Nested modifier stack: a likelihood weight over an affine transform, so
    # the gradient flows through both wrappers at once — the inner delay
    # params (θ[1], θ[2]) and the affine scale (θ[3]) and shift (θ[4]). The
    # weights stay inactive `Constant` data.
    wts_nest = [3.0, 1.0, 4.0, 2.0]
    _push!(
        "Weighted Affine LogNormal nested logpdf",
        (
            θ,
            obs,
            cts
        ) -> _sum_records(
            (θ, x, n) -> logpdf(
                weight(
                    affine(
                        LogNormal(θ[1], θ[2]);
                        scale = θ[3], shift = θ[4]
                    ),
                    n
                ),
                x
            ),
            θ, obs, cts
        ),
        [1.0, 0.5, 2.0, 1.0], (Constant(obs_aff), Constant(wts_nest))
    )

    # ComposedDistributions extension: `thin(seq, p)` collapses a
    # `Sequential` chain to its observed convolved total, and the forward op
    # is transparent to that total's logpdf. The differentiated params sit on
    # the leading Gamma step so the gradient flows through the AD-safe numeric
    # convolution quadrature; the trailing LogNormal is the integration
    # component (its window quantile stays off the AD path). This mirrors
    # ConvolvedDistributions' own Gamma+LogNormal AD scenario.
    _push!(
        "Transformed thin Sequential observed-total logpdf",
        (
            θ,
            obs
        ) -> sum(
            x -> logpdf(
                thin(
                    sequential(
                        :a => Gamma(θ[1], θ[2]),
                        :b => LogNormal(0.5, 0.4)
                    ),
                    0.3
                ),
                x
            ),
            obs
        ),
        [2.0, 1.0], (Constant(obs),)
    )

    # ComposedDistributions extension: `weight(seq, w)` collapses a
    # `Sequential` chain to its observed convolved total and weights that
    # total's logpdf. Same Gamma+LogNormal chain as the `thin` scenario
    # above; the weights are data.
    _push!(
        "Weighted Sequential observed-total logpdf",
        (
            θ,
            obs,
            cts
        ) -> _sum_records(
            (θ, x, n) -> logpdf(
                weight(
                    sequential(
                        :a => Gamma(θ[1], θ[2]),
                        :b => LogNormal(0.5, 0.4)
                    ),
                    n
                ),
                x
            ),
            θ, obs, cts
        ),
        [2.0, 1.0], (Constant(obs), Constant(counts))
    )

    # ConvolvedDistributions extension: `cdf(convolved(modify(...), ...), x)`
    # routes the Modified component's survival through the AD-safe CDF family
    # while reconstructing primal integration windows via `primal_distribution`.
    _push!(
        "Convolved Modified Gamma+LogNormal cdf",
        (θ, x_eval) -> cdf(
            convolved(modify(Gamma(θ[1], θ[2]), θ[3]), LogNormal(0.5, 0.4)),
            x_eval
        ),
        [2.0, 1.0, 0.4], (Constant(6.0),)
    )

    # CensoredDistributions interop, in both directions. A censored law over a
    # modified delay (the gradient flows through the base params and the
    # effect) and a modifier over a censored law.
    _push!(
        "PrimaryCensored Modified Gamma logpdf",
        (θ, x_eval) -> logpdf(
            primary_censored(
                modify(Gamma(θ[1], θ[2]), θ[3]), Uniform(0.0, 1.0)
            ),
            x_eval
        ),
        [2.0, 1.5, 0.4], (Constant(3.0),)
    )
    _push!(
        "IntervalCensored Modified Gamma logpdf",
        (θ, x_eval) -> logpdf(
            interval_censored(modify(Gamma(θ[1], θ[2]), θ[3]), 1.0), x_eval
        ),
        [2.0, 1.5, 0.4], (Constant(3.0),)
    )
    _push!(
        "Modified PrimaryCensored Gamma cdf",
        (θ, x_eval) -> cdf(
            modify(
                primary_censored(Gamma(θ[1], θ[2]), Uniform(0.0, 1.0)), θ[3]
            ),
            x_eval
        ),
        [2.0, 1.5, 0.4], (Constant(3.0),)
    )
    _push!(
        "Weighted PrimaryCensored Gamma logpdf",
        (θ, x_eval) -> logpdf(
            weight(
                primary_censored(Gamma(θ[1], θ[2]), Uniform(0.0, 1.0)), θ[3]
            ),
            x_eval
        ),
        [2.0, 1.5, 3.0], (Constant(3.0),)
    )

    # Distribution-function and quantile coverage. Each wrapper's cdf family
    # and inverse paths, differentiated through the inner params, the
    # wrapper's own parameters and the effect.
    q_eval = 0.6
    for (nm, fn) in (
            ("cdf", cdf),
            ("logcdf", logcdf),
            ("ccdf", ccdf),
            ("logccdf", logccdf),
        )
        _push!(
            "Modified LogNormal log-link $(nm)",
            (θ, x_eval) -> fn(modify(LogNormal(θ[1], θ[2]), θ[3]), x_eval),
            [1.0, 0.5, 0.4], (Constant(2.2),)
        )
        _push!(
            "Modified LogNormal identity-link $(nm)",
            (θ, x_eval) -> fn(
                modify(LogNormal(θ[1], θ[2]), exp(θ[3]); link = identity),
                x_eval
            ),
            [1.0, 0.5, -0.9], (Constant(2.2),)
        )
        _push!(
            "Affine LogNormal $(nm)",
            (θ, x_eval) -> fn(
                affine(LogNormal(θ[1], θ[2]); scale = θ[3], shift = θ[4]),
                x_eval
            ),
            [1.0, 0.5, 2.0, 1.0], (Constant(6.0),)
        )
        _push!(
            "Weighted LogNormal $(nm)",
            (θ, x_eval) -> fn(weight(LogNormal(θ[1], θ[2]), θ[3]), x_eval),
            [1.0, 0.5, 3.0], (Constant(2.2),)
        )
    end
    _push!(
        "Modified LogNormal log-link quantile",
        (θ, q) -> quantile(modify(LogNormal(θ[1], θ[2]), θ[3]), q),
        [1.0, 0.5, 0.4], (Constant(q_eval),)
    )
    _push!(
        "Modified LogNormal log-link invlogccdf",
        (θ, lq) -> invlogccdf(modify(LogNormal(θ[1], θ[2]), θ[3]), lq),
        [1.0, 0.5, 0.4], (Constant(log(1 - q_eval)),)
    )
    _push!(
        "Affine LogNormal quantile",
        (θ, q) -> quantile(
            affine(LogNormal(θ[1], θ[2]); scale = θ[3], shift = θ[4]), q
        ),
        [1.0, 0.5, 2.0, 1.0], (Constant(q_eval),)
    )

    # Piecewise-constant hazard multipliers (`gate`): gradient through the
    # inner params, with the breaks held fixed.
    _push!(
        "Modified gate LogNormal logpdf",
        (θ, x_eval) -> logpdf(gate(LogNormal(θ[1], θ[2]), 1.0, 4.0), x_eval),
        [1.0, 0.5], (Constant(2.2),)
    )
    _push!(
        "Modified gate LogNormal cdf",
        (θ, x_eval) -> cdf(gate(LogNormal(θ[1], θ[2]), 1.0, 4.0), x_eval),
        [1.0, 0.5], (Constant(2.2),)
    )
    _push!(
        "Modified piecewise_effect LogNormal logpdf",
        (θ, x_eval) -> logpdf(
            modify(
                LogNormal(θ[1], θ[2]),
                piecewise_effect(;
                    breaks = [1.0, 3.0], multipliers = [0.5, θ[3], 0.2]
                );
                link = log
            ), x_eval
        ),
        [1.0, 0.5, 1.5], (Constant(2.2),)
    )

    # A gate rebuilt through its accessors, with the window and the open
    # multiplier active: a fit replaces the effect parameters alone.
    _push!(
        "Modified gate with_effect window and multiplier logpdf",
        (θ, x_eval) -> begin
            g = gate(LogNormal(θ[1], θ[2]), 1.0, 4.0)
            br = ModifiedDistributions.get_breaks(g)
            m = ModifiedDistributions.get_multipliers(g)
            effect = piecewise_effect(;
                breaks = [br[1] + θ[3], br[2]], multipliers = [m[1], θ[4], m[3]]
            )
            return logpdf(ModifiedDistributions.with_effect(g, effect), x_eval)
        end,
        [1.0, 0.5, 0.2, 1.3], (Constant(2.2),)
    )

    # The per-bin effect read back as plain scalars through `params`.
    _push!(
        "Modified discrete per-bin params sum",
        (θ, base) -> sum(
            abs2, Distributions.params(modify(base, θ; link = logit))[3]
        ),
        [0.1, 0.2, -0.1, 0.3, 0.0],
        (Constant(disc_base),)
    )

    # A detection probability that is constant between breaks: the mass, cdf
    # and ccdf are closed forms, differentiated in the base, the breaks and the
    # probabilities.
    _push!(
        "TimeThinned piecewise cdf",
        (θ, x_eval) -> cdf(
            thin(LogNormal(θ[1], θ[2]), [θ[3]], [θ[4], θ[5]]), x_eval
        ),
        [1.0, 0.5, 2.0, 0.3, 0.8], (Constant(3.0),)
    )
    _push!(
        "TimeThinned piecewise ccdf",
        (θ, x_eval) -> ccdf(
            thin(Weibull(θ[1], θ[2]), [θ[3], θ[3] + 1.5], [θ[4], θ[5], 0.5]),
            x_eval
        ),
        [1.8, 2.0, 1.5, 0.3, 0.8], (Constant(2.8),)
    )
    _push!(
        "TimeThinned piecewise occurrence probability",
        θ -> occurrence_probability(
            thin(Weibull(θ[1], θ[2]), [θ[3]], [θ[4], θ[5]])
        ),
        [1.5, 2.0, 1.2, 0.4, 0.9], ()
    )

    # A closed period that does not happen, and one that does not end.
    _push!(
        "TimeThinned piecewise with breaks at Inf",
        (θ, x) -> sum(((Inf, Inf), (θ[4], Inf))) do (closes, opens)
            d = thin(
                LogNormal(θ[1], θ[2]), [closes, opens], [1.0, θ[3], 1.0]
            )
            return logpdf(d, x) + cdf(d, x) + ccdf(d, x) + mean(d)
        end,
        [1.0, 0.5, 0.3, 2.0], (Constant(3.0),)
    )

    # A calendar-time piecewise effect re-origined to time since an origin: the
    # gradient reaches the origin offset through the shifted breaks.
    _push!(
        "Modified piecewise shifted effect cdf",
        (θ, x_eval) -> cdf(
            modify(
                Weibull(θ[1], θ[2]),
                ModifiedDistributions.shift_effect(
                    piecewise_effect(;
                        breaks = [θ[3], θ[3] + 2.0],
                        multipliers = [1.0, θ[4], 0.5]
                    ),
                    θ[5]
                )
            ),
            x_eval
        ),
        [1.5, 2.0, 4.0, 2.0, 3.0], (Constant(2.5),)
    )

    # A law conditioned on an event, scored with the probability of the event
    # as a function of the base so the gradient moves with its parameters.
    _push!(
        "ConditionedOn LogNormal logpdf",
        (θ, x_eval) -> logpdf(
            conditioned_on(
                LogNormal(θ[1], θ[2]), x -> x > 1.5; prob = b -> ccdf(b, 1.5)
            ), x_eval
        ),
        [1.0, 0.5], (Constant(2.2),)
    )
    _push!(
        "ConditionedOn Weibull logpdf",
        (θ, x_eval) -> logpdf(
            conditioned_on(
                Weibull(θ[1], θ[2]), x -> x > 1.0; prob = b -> ccdf(b, 1.0)
            ), x_eval
        ),
        [1.5, 2.0], (Constant(2.2),)
    )

    # The modifier parameters a fit estimates, set through the leaf-protocol
    # setter the codec uses: the gradient reaches each value through the
    # rebuild.
    _push!(
        "Extras affine scale and shift logpdf",
        (θ, x_eval) -> logpdf(
            set_extra_leaf_params(
                affine(Gamma(2.0, 1.0); scale = 2.0, shift = 0.5),
                (scale = θ[1], shift = θ[2])
            ), x_eval
        ),
        [1.5, 0.3], (Constant(2.2),)
    )
    _push!(
        "Extras thin factor over affine logpdf",
        (θ, x_eval) -> logpdf(
            set_extra_leaf_params(
                thin(affine(Gamma(2.0, 1.0); scale = 2.0, shift = 0.5), 0.6),
                (thin = θ[1], shift = θ[2], scale = θ[3])
            ), x_eval
        ),
        [0.4, 0.3, 1.8], (Constant(2.2),)
    )
    _push!(
        "Extras tilt rate cdf",
        (θ, x_eval) -> cdf(
            set_extra_leaf_params(
                ModifiedDistributions.Tilted(Gamma(2.0, 1.0), 0.2),
                (rate = θ[1],)
            ), x_eval
        ),
        [0.1], (Constant(2.2),)
    )
    _push!(
        "Extras hazard effect logpdf",
        (θ, x_eval) -> logpdf(
            set_extra_leaf_params(
                modify(Weibull(1.5, 2.0), 0.3), (effect = θ[1],)
            ), x_eval
        ),
        [0.4], (Constant(2.2),)
    )
    _push!(
        "Extras piecewise breaks and multiplier logpdf",
        (θ, x_eval) -> logpdf(
            set_extra_leaf_params(
                modify(
                    Weibull(1.5, 2.0),
                    piecewise_effect(;
                        breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5]
                    )
                ),
                (
                    breaks_1 = θ[1], breaks_2 = θ[2], multiplier_1 = θ[4],
                    multiplier_2 = θ[3], multiplier_3 = θ[5],
                )
            ), x_eval
        ),
        [1.2, 3.1, 1.5, 0.9, 0.6], (Constant(2.2),)
    )
    _push!(
        "Extras gate window logpdf",
        (θ, x_eval) -> logpdf(
            set_extra_leaf_params(
                gate(Weibull(1.5, 2.0), 1.0, 3.0),
                (breaks_1 = θ[1], breaks_2 = θ[2])
            ), x_eval
        ),
        [0.8, 3.2], (Constant(2.2),)
    )
    _push!(
        "Extras piecewise thin breaks and probabilities cdf",
        (θ, x_eval) -> cdf(
            set_extra_leaf_params(
                thin(LogNormal(1.0, 0.5), [1.0], [0.3, 0.8]),
                (thin_breaks_1 = θ[1], thin_prob_1 = θ[2], thin_prob_2 = θ[3])
            ), x_eval
        ),
        [1.2, 0.35, 0.75], (Constant(3.0),)
    )
    _push!(
        "Extras per-bin effect cdf",
        (θ, x_eval) -> cdf(
            set_extra_leaf_params(
                modify(
                    Binomial(4, 0.5), [0.1, 0.2, -0.1, 0.3, 0.0]; link = logit
                ),
                (
                    effect_1 = θ[1], effect_2 = θ[2], effect_3 = θ[3],
                    effect_4 = θ[4], effect_5 = θ[5],
                )
            ), x_eval
        ),
        [0.1, 0.4, -0.1, 0.3, -0.2], (Constant(2.0),)
    )

    # Discrete per-bin reporting hazard: cdf path.
    _push!(
        "Modified discrete logit-link per-bin cdf",
        (θ, base, x_eval) -> cdf(modify(base, θ; link = logit), x_eval),
        [0.1, 0.2, -0.1, 0.3, 0.0],
        (Constant(disc_base), Constant(2.0))
    )

    # A batch of points on a law whose base is fitted too.
    _push!(
        "Modified discrete NegativeBinomial batch cdf",
        (θ, xs) -> sum(
            cdf(modify(NegativeBinomial(θ[1], 0.4), θ[2:6]; link = logit), xs)
        ),
        [5.0, 0.1, 0.2, -0.1, 0.3, 0.0], (Constant([0.0, 2.0, 2.0, 3.0]),)
    )

    # Negative additive effect: the clamped closed form, at each base's own
    # 90th-percentile point (a fixed `x` can fall in a clamped-to-zero band).
    x90_w = quantile(Weibull(2.0, 3.0), 0.9)
    _push!(
        "Modified Weibull identity-link negative additive logpdf",
        (θ, x_eval) -> logpdf(
            modify(Weibull(2.0, 3.0), θ[1]; link = identity), x_eval
        ),
        [-0.3], (Constant(x90_w),)
    )
    _push!(
        "Modified Weibull identity-link negative additive cdf",
        (θ, x_eval) -> cdf(
            modify(Weibull(2.0, 3.0), θ[1]; link = identity), x_eval
        ),
        [-0.3], (Constant(x90_w),)
    )
    _push!(
        "Modified LogNormal identity-link negative additive cdf",
        (θ, x_eval) -> cdf(
            modify(LogNormal(1.5, 0.5), θ[1]; link = identity), x_eval
        ),
        [-0.3], (Constant(quantile(LogNormal(1.5, 0.5), 0.9)),)
    )

    # Clamped additive Gamma base parameters, closed form and quadrature.
    obs_ga = [2.5, 3.5, 5.0, 6.5]
    _push!(
        "Modified clamped additive Gamma base and effect logpdf",
        (θ, obs) -> sum(
            x -> logpdf(modify(Gamma(θ[1], θ[2]), θ[3]; link = identity), x),
            obs
        ),
        [3.0, 1.0, -0.4], (Constant(obs_ga),)
    )
    _push!(
        "Modified numeric quadrature clamped additive Gamma base and " *
            "effect logpdf",
        (θ, obs) -> sum(
            x -> logpdf(
                modify(Gamma(θ[1], θ[2]), _ -> θ[3]; link = identity), x
            ),
            obs
        ),
        [3.0, 1.0, -0.4], (Constant(obs_ga),)
    )
    # The hazard of this base falls below the effect far past its bulk.
    for (name, effect) in (
            ("negative additive", β -> β), ("function additive", β -> (_ -> β)),
        )
        _push!(
            "Modified $name LogNormal logccdf past the bulk of the base",
            (θ, x) -> logccdf(
                modify(
                    LogNormal(θ[1], θ[2]), effect(θ[3]); link = identity
                ), x
            ),
            [1.0, 0.3, -1.0], (Constant(50.0),)
        )
    end
    # The density at a fixed end of the support is the limit from inside.
    for (name, effect) in (
            ("negative additive", β -> -β),
            ("function additive", β -> (_ -> β)),
        )
        _push!(
            "Modified $name truncated LogNormal logpdf at the end",
            (θ, x) -> logpdf(
                modify(
                    truncated(LogNormal(θ[1], θ[2]); upper = 4.0), effect(θ[3]);
                    link = identity
                ), x
            ),
            [1.0, 0.5, 0.2], (Constant(4.0),)
        )
    end
    # A singular base hazard at the support minimum must not give `0 * Inf`.
    _push!(
        "Modified numeric quadrature clamped additive singular Gamma " *
            "logccdf wrt x",
        θ -> logccdf(modify(Gamma(0.5, 1.0), _ -> -0.1; link = identity), θ[1]),
        [1.5], ()
    )
    _push!(
        "Modified numeric quadrature clamped additive Gamma logccdf from " *
            "the minimum",
        θ -> sum(
            x -> logccdf(
                modify(Gamma(θ[1], 1.0), _ -> -0.1; link = identity), x
            ),
            (0.0, 1.5)
        ),
        [0.5], ()
    )

    # The numeric path against base params and a callable proportional effect.
    _push!(
        "Modified numeric quadrature log-link Gamma logccdf",
        (θ, x_eval) -> logccdf(
            modify(Gamma(2.0, 1.5), _ -> θ[1]; link = log), x_eval
        ),
        [0.3], (Constant(2.0),)
    )
    _push!(
        "Modified numeric quadrature log-link LogNormal base logccdf",
        (θ, x_eval) -> logccdf(
            modify(LogNormal(θ[1], 0.5), _ -> 0.3; link = log), x_eval
        ),
        [0.4], (Constant(2.0),)
    )

    # Piecewise effect: multipliers, a breakpoint, and the gate window.
    _push!(
        "Modified piecewise_effect Weibull multipliers logpdf",
        (θ, x_eval) -> logpdf(
            modify(
                Weibull(1.5, 2.0),
                piecewise_effect(; breaks = [1.0, 3.0], multipliers = θ);
                link = log
            ), x_eval
        ),
        [1.0, 2.0, 0.5], (Constant(2.0),)
    )
    _push!(
        "Modified piecewise_effect Weibull breakpoint logpdf",
        (θ, x_eval) -> logpdf(
            modify(
                Weibull(1.5, 2.0),
                piecewise_effect(;
                    breaks = [θ[1], 3.0], multipliers = [1.0, 2.0, 0.5]
                );
                link = log
            ), x_eval
        ),
        [1.0], (Constant(2.0),)
    )
    _push!(
        "Modified piecewise_effect Gamma batch loglikelihood",
        (θ, xs) -> loglikelihood(
            modify(
                Gamma(θ[1], 1.0),
                piecewise_effect(;
                    breaks = [θ[2], 3.0], multipliers = θ[3:5]
                );
                link = log
            ), xs
        ),
        [2.0, 1.0, 0.5, 2.0, 1.2], (Constant([0.5, 1.5, 1.7, 4.0]),)
    )
    # A batch shares one mesh, or one search for where the hazard is cut off.
    for (name, link, effect) in (
            ("function", log, β -> (t -> β * exp(-t))),
            ("function additive", identity, β -> (t -> -β * exp(-t))),
            ("negative additive", identity, β -> -β),
        )
        _push!(
            "Modified $name effect Gamma batch loglikelihood",
            (θ, xs) -> loglikelihood(
                modify(Gamma(θ[1], θ[2]), effect(θ[3]); link), xs
            ),
            [2.0, 1.5, 0.1], (Constant([0.5, 4.0, 1.5, 1.5]),)
        )
    end
    # A constant array of the caller's beside fitted values, as fixed break
    # times usually are.
    _push!(
        "Modified piecewise_effect constant breaks loglikelihood",
        (θ, xs) -> loglikelihood(
            modify(
                Gamma(θ[1], 1.0),
                piecewise_effect(;
                    breaks = _FIXED_BREAKS, multipliers = θ[2:4]
                )
            ), xs
        ),
        [2.0, 0.5, 2.0, 1.2], (Constant([0.5, 1.5, 4.0]),)
    )
    _push!(
        "TimeThinned constant breaks logpdf",
        (θ, x_eval) -> logpdf(
            thin(Gamma(θ[1], 1.0), _FIXED_BREAKS, θ[2:4]), x_eval
        ),
        [2.0, 0.9, 0.5, 0.3], (Constant(1.5),)
    )
    _push!(
        "Modified discrete constant effects logpdf",
        (θ, x_eval) -> logpdf(
            modify(NegativeBinomial(θ[1], 0.4), _FIXED_EFFECTS; link = logit),
            x_eval
        ),
        [5.0], (Constant(2.0),)
    )
    # A `Gamma` inverts through a special function with no derivative.
    for (label, wrap) in (
            ("affine", (g, e) -> affine(g; scale = e)),
            ("Modified log-link", (g, e) -> modify(g, e)),
        )
        _push!(
            "$(label) Gamma quantile",
            (θ, p) -> quantile(wrap(Gamma(θ[1], θ[2]), θ[3]), p),
            [2.0, 1.0, 0.7], (Constant(0.5),)
        )
    end
    _push!(
        "Modified gate Weibull logpdf and cdf",
        function (θ, x_eval)
            d = gate(Weibull(θ[1], θ[2]), θ[3], θ[4])
            # Inside the window, and on each side of it, where only the `cdf`
            # has a gradient.
            return logpdf(d, x_eval) + cdf(d, x_eval) +
                sum(x -> pdf(d, x) + cdf(d, x), (0.2, 4.0))
        end,
        [1.5, 2.0, 0.5, 3.0], (Constant(1.2),)
    )
    _push!(
        "Modified piecewise_effect LogNormal quantile",
        (θ, p) -> quantile(
            modify(
                LogNormal(θ[1], θ[2]),
                piecewise_effect(; breaks = [θ[3]], multipliers = θ[4:5])
            ), p
        ),
        [0.5, 0.5, 0.5, 0.7, 1.4], (Constant(0.5),)
    )
    _push!(
        "Modified gate Weibull window occurrence_probability",
        θ -> occurrence_probability(gate(Weibull(1.5, 2.0), θ[1], 3.0)),
        [1.0], ()
    )

    # invlogccdf of a log-link law against the implicit-function derivative.
    _push!(
        "Modified Exponential log-link invlogccdf wrt effect",
        (θ, lp) -> invlogccdf(modify(Exponential(2.0), θ[1]; link = log), lp),
        [0.3], (Constant(-2.0),)
    )

    # Wrappers as a leaf, inside a convolved sum, and inside a composed chain.
    # A sum refuses a weighted part, so its weight goes on the sum.
    inside(wrap, g, h) = convolved(wrap(g), h)
    outside(wrap, g, h) = wrap(convolved(g, h))
    for (label, wrap, sum_with) in (
            ("affine", g -> affine(g; scale = 1.5, shift = 0.5), inside),
            ("weight", g -> weight(g, 2.0), outside),
            ("thin", g -> thin(g, 0.7), inside),
        )
        _push!(
            "$(label) Gamma leaf cdf",
            (θ, x_eval) -> cdf(wrap(Gamma(θ[1], θ[2])), x_eval),
            [2.0, 1.0], (Constant(3.0),)
        )
        _push!(
            "Convolved $(label) Gamma+LogNormal cdf",
            (θ, x_eval) -> cdf(
                sum_with(wrap, Gamma(θ[1], θ[2]), LogNormal(0.5, 0.4)), x_eval
            ),
            [2.0, 1.0], (Constant(6.0),)
        )
        _push!(
            "Sequential $(label) Gamma step logpdf",
            (θ, x_eval) -> logpdf(
                sequential(
                    :a => wrap(Gamma(θ[1], θ[2])), :b => LogNormal(0.5, 0.4)
                ), x_eval
            ),
            [2.0, 1.0], (Constant([3.2, 1.1]),)
        )
        _push!(
            "Sequential $(label) Gamma event cdf",
            (θ, x_eval) -> cdf(
                event(
                    sequential(
                        :a => wrap(Gamma(θ[1], θ[2])), :b => LogNormal(0.5, 0.4)
                    ), :a
                ), x_eval
            ),
            [2.0, 1.0], (Constant(3.0),)
        )
    end
    _push!(
        "Convolved affine LogNormal+Gamma cdf",
        (θ, x_eval) -> cdf(
            convolved(
                affine(LogNormal(θ[1], θ[2]); scale = θ[3], shift = θ[4]),
                Gamma(2.0, 1.0)
            ), x_eval
        ),
        [1.0, 0.5, 1.5, 0.5], (Constant(8.0),)
    )
    # Modified as the last convolved component exercises the pdf path.
    _push!(
        "Convolved LogNormal+Modified Gamma pdf",
        (θ, x_eval) -> pdf(
            convolved(LogNormal(0.5, 0.4), modify(Gamma(θ[1], θ[2]), θ[3])),
            x_eval
        ),
        [2.0, 1.0, 0.4], (Constant(6.0),)
    )

    # CensoredDistributions interop, the remaining directions.
    _push!(
        "PrimaryCensored Modified Gamma cdf",
        (θ, x_eval) -> cdf(
            primary_censored(
                modify(Gamma(θ[1], 1.5), θ[2]), Uniform(0.0, 1.0)
            ),
            x_eval
        ),
        [2.0, 0.4], (Constant(3.0),)
    )
    _push!(
        "Modified PrimaryCensored Gamma logpdf",
        (θ, x_eval) -> logpdf(
            modify(
                primary_censored(Gamma(θ[1], 1.5), Uniform(0.0, 1.0)), θ[2]
            ),
            x_eval
        ),
        [2.0, 0.4], (Constant(3.0),)
    )
    _push!(
        "Affine PrimaryCensored Gamma logpdf",
        (θ, x_eval) -> logpdf(
            affine(
                primary_censored(Gamma(θ[1], 1.5), Uniform(0.0, 1.0));
                scale = θ[2]
            ),
            x_eval
        ),
        [2.0, 0.4], (Constant(3.0),)
    )

    # A sum over a law whose density jumps, with everything fitted, breaks too.
    for (label, wrap) in (
            (
                "piecewise effect",
                (b, x) -> modify(
                    b, piecewise_effect(; breaks = x[1:2], multipliers = x[3:5])
                ),
            ),
            ("piecewise thin", (b, x) -> thin(b, x[1:2], x[3:5])),
            ("gate", (b, x) -> gate(b, x[1], x[2])),
            (
                "negative additive",
                (b, x) -> modify(b, -x[3]; link = identity),
            ),
        )
        _push!(
            "Convolved $(label) Weibull logpdf and cdf",
            function (θ, x_eval)
                d = convolved(
                    wrap(Weibull(θ[1], θ[2]), θ[4:8]), Gamma(θ[3], 1.0)
                )
                return logpdf(d, x_eval) + cdf(d, x_eval)
            end,
            [1.5, 2.0, 2.0, 1.0, 3.0, 0.3, 0.8, 0.5], (Constant(4.0),)
        )
    end

    # A tilted `Gamma` is a `Gamma`, so its `cdf` goes through the safe hook.
    _push!(
        "Tilted Gamma safe cdf",
        (θ, x_eval) -> cdf_ad_safe(tilt(Gamma(θ[1], θ[2]), θ[3]), x_eval),
        [2.0, 1.0, -0.3], (Constant(2.0),)
    )

    # Effects by report day, with the baseline delay fitted too.
    _push!(
        "Hazard effects matrix with a fitted Weibull baseline",
        function (θ, weights)
            edges = [cdf(Weibull(θ[1], θ[2]), Float64(d)) for d in 1:7]
            pmf = (edges[2:end] .- edges[1:(end - 1)]) ./ edges[end]
            effects = Matrix{eltype(θ)}(undef, 6, 4)
            for t in 1:4, d in 1:6
                effects[d, t] = θ[3 + (t + d) % 3]
            end
            p = ModifiedDistributions.apply_hazard_effects(pmf, effects)
            total = zero(eltype(p))
            for i in eachindex(p)
                total += weights[i] * p[i]
            end
            return total
        end,
        [1.5, 2.0, 0.2, -0.4, 0.3],
        (Constant([sin(i * j) for i in 1:6, j in 1:4]),)
    )

    # A linear trend, written as a parameter times a range of whole numbers. On
    # its own such a product has a gradient of zero under Enzyme.
    _push!(
        "Hazard effects with a linear trend over whole days",
        function (θ, pmf)
            change = ModifiedDistributions.apply_hazard_effects
            up, down = change(pmf, θ[1] .* (1:6)), change(pmf, (1:6) ./ θ[2])
            return sum((up[i] + 2 * down[i]) * sin(1.7 * i) for i in 1:6)
        end,
        [0.2, 8.0], (Constant([0.1, 0.25, 0.3, 0.2, 0.1, 0.05]),)
    )
    _push!(
        "Modified NegativeBinomial with a linear trend by day",
        (θ, xs) -> sum(
            x -> logpdf(
                modify(
                    NegativeBinomial(3.0, 0.4), θ[1] .* (1:5); link = logit
                ), x
            ), xs
        ),
        [0.2], (Constant([0, 1, 3, 4]),)
    )

    # Whole-number breaks, beside the ends of the support, which are not.
    _push!(
        "Piecewise thin with whole-number breaks",
        (θ, breaks) -> cdf(
            thin(Gamma(θ[1], θ[2]), breaks, [0.2, θ[3], 0.9]), 3
        ),
        [2.0, 4.0, 0.5], (Constant([1, 5]),)
    )

    # A segment with no length, as `cdf(LogNormal(mu, sigma), 0.0)` has a
    # gradient of `NaN`.
    _push!(
        "Mean of a piecewise thin with a break where the law starts",
        (θ, breaks) -> mean(
            thin(LogNormal(θ[1], θ[2]), breaks, [0.5, θ[3], 0.9, 1.0])
        ),
        [1.0, 0.5, 0.7], (Constant([0.0, 2.0, 4.0]),)
    )

    # A time given as a whole number, as days often are.
    _push!(
        "Modified and thinned Weibull at a whole-number time",
        (θ, x) -> logpdf(modify(Weibull(θ[1], θ[2]), θ[3]), x) +
            cdf(thin(Weibull(θ[1], θ[2]), 0.3), x),
        [2.0, 4.0, 0.3], (Constant(3),)
    )

    # A share that is reported, a delay for each date and an effect by date,
    # with everything fitted, for a few dates and for many.
    hazard_effects = ModifiedDistributions.apply_hazard_effects
    date_effects = ModifiedDistributions.apply_date_effects
    waves(p) = sum(p[i] * sin(1.7 * i) for i in eachindex(p))
    function daily(θ, delays)
        p = [exp(-θ[1] * d) for d in 1:delays]
        return θ[2] .* p ./ sum(p)
    end
    for (size, delays, dates) in (("small", 4, 3), ("large", 15, 40))
        θ = [0.4, 0.6, 0.3]
        by_date(θ) = [θ[3] * sin(1.0 * i) for i in 1:(delays + dates - 1)]
        by_delay(θ) = [θ[3] * sin(1.0 * i) for i in 1:delays]
        each_day(θ) = [
            θ[2] * exp(-θ[1] * d) * -expm1(-θ[1]) * (1 - t / 100)
                for d in 0:(delays - 1), t in 1:dates
        ]
        both(θ) = [θ[3] * cos(1.0 * d * t) for d in 1:delays, t in 1:dates]
        _push!(
            "Hazard effects on a partly reported delay ($size)",
            θ -> waves(hazard_effects(daily(θ, delays), by_delay(θ))), θ, ()
        )
        _push!(
            "Hazard effects with a delay for each date ($size)",
            θ -> waves(hazard_effects(each_day(θ), both(θ))), θ, ()
        )
        _push!(
            "Date effects on one delay ($size)",
            θ -> waves(date_effects(daily(θ, delays), by_date(θ))), θ, ()
        )
        _push!(
            "Date effects with a delay for each date ($size)",
            θ -> waves(date_effects(each_day(θ), by_date(θ))), θ, ()
        )
        by_place(θ) = [
            θ[3] * cos(1.0 * d * t + j)
                for d in 1:delays, j in 1:2, t in 1:dates
        ]
        _push!(
            "Hazard effects by delay, place and date ($size)",
            θ -> waves(
                hazard_effects(
                    hazard_effects(daily(θ, delays), by_place(θ)), by_place(θ)
                )
            ), θ, ()
        )
    end

    # A chance of zero on the first day, one in the middle and the last.
    zero_days = (
        ("first", [0.0, 0.5, 0.3, 0.2]), ("middle", [0.4, 0.0, 0.4, 0.2]),
        ("last", [0.5, 0.3, 0.2, 0.0]),
    )
    for (day, pmf) in zero_days
        tilts(η) = [η * sin(1.0 * i) for i in 1:6]
        _push!(
            "Date effects with a known chance of zero ($day day)",
            θ -> waves(date_effects(θ[1] .* pmf, tilts(θ[2]))), [0.8, 0.6], ()
        )
    end

    # Each part fitted alone, as the other is then not differentiated, with
    # reports closed on two dates and a delay that is a law of the user's own.
    closed = [0.2, -Inf, 0.4, -0.3, -Inf, 0.1]
    falls = [0.4, 0.3, 0.2, 0.1]
    _push!(
        "Date effects with only the effects fitted",
        (θ, pmf) -> waves(date_effects(pmf, θ)),
        [0.2, -0.5, 0.4, -0.3, 0.7, 0.1], (Constant(falls),)
    )
    _push!(
        "Date effects with only the delay fitted and closed dates",
        (θ, effects) -> waves(date_effects(θ, effects)),
        falls, (Constant(closed),)
    )
    _push!(
        "Hazard effects with only the effects fitted",
        (θ, pmf) -> waves(hazard_effects(pmf, reshape(θ, 4, 3))),
        [0.3 * cos(2.0 * i) for i in 1:12], (Constant(falls),)
    )
    _push!(
        "Date effects on a modified delay with closed dates",
        function (θ, closes)
            delay = affine(modify(Gamma(θ[1], θ[2]), θ[3]); shift = -0.5)
            edges = [cdf(delay, Float64(d)) for d in 0:4]
            open_days = map(c -> isfinite(c) ? c : 0.0, closes)
            effects = θ[4] .* open_days .+ (closes .- open_days)
            return waves(date_effects(diff(edges), effects))
        end,
        [2.0, 1.2, 0.3, 0.6], (Constant(closed),)
    )
    # The result is written over before the reverse pass.
    _push!(
        "Date effects changed in place",
        function (θ, pmf)
            p = date_effects(pmf, θ)
            total = waves(p)
            for i in eachindex(p)
                p[i] = p[i]^2 + total
            end
            return waves(p)
        end,
        [0.2, -0.5, 0.4, -0.3, 0.7, 0.1], (Constant(falls),)
    )

    # Many weighted days under a hazard that changes every day.
    _push!(
        "Piecewise daily weighted loglikelihood",
        (θ, days, counts) -> loglikelihood(
            weight(
                modify(
                    Exponential(1.0), piecewise_effect(;
                        breaks = collect(1.0:9.0),
                        multipliers = θ[1] * (1 - θ[2]) .* counts
                    )
                )
            ), (values = days, weights = counts)
        ),
        [0.2, 0.3], (Constant(collect(0.5:9.5)), Constant(collect(1.0:10.0)))
    )

    # Breaks past the end of a bounded base, where the survival is zero.
    _push!(
        "Piecewise far breaks truncated Normal logpdf",
        (θ, x_eval) -> logpdf(
            modify(
                truncated(Normal(θ[1], θ[2]); lower = 0.0, upper = 8.0),
                piecewise_effect(;
                    breaks = [0.4, 9.0, 1.0e4],
                    multipliers = [θ[3], 1.4, 1.4, 1.4]
                )
            ), x_eval
        ),
        [2.0, 1.0, 0.7], (Constant(0.6),)
    )

    # A function effect on a law with no lower end.
    _push!(
        "Function effect Normal logpdf",
        (θ, x_eval) -> logpdf(
            modify(Normal(θ[1], θ[2]), t -> θ[3] * exp(-t^2)), x_eval
        ),
        [1.0, 1.0, 0.3], (Constant(0.7),)
    )

    # An added hazard at 0, where the density of the base is zero.
    _push!(
        "Additive Gamma logpdf at zero",
        (θ, x_eval) -> logpdf(
            modify(Gamma(θ[1], θ[2]), θ[3]; link = identity), x_eval
        ),
        [2.0, 1.5, 0.3], (Constant(0.0),)
    )
    _push!(
        "Additive function Gamma logpdf at zero",
        (θ, x_eval) -> logpdf(
            modify(Gamma(θ[1], θ[2]), t -> θ[3]; link = identity), x_eval
        ),
        [2.0, 1.5, 0.3], (Constant(0.0),)
    )
    # Past the end of a bounded base that may never happen.
    _push!(
        "Additive thinned Uniform cdf past the end",
        (θ, x_eval) -> cdf(
            modify(thin(Uniform(0.0, θ[1]), θ[2]), θ[3]; link = identity),
            x_eval
        ),
        [2.5, 0.6, 0.3], (Constant(10.0),)
    )

    # A base with a point mass at each end, scored at both and in between.
    for (label, wrap) in (
            ("log", (b, a) -> modify(b, a)),
            ("additive", (b, a) -> modify(b, a; link = identity)),
            ("negative additive", (b, a) -> modify(b, -a; link = identity)),
            (
                "piecewise",
                (b, a) -> modify(
                    b,
                    piecewise_effect(; breaks = [1.2], multipliers = [a, 1.4])
                ),
            ),
            ("affine", (b, a) -> affine(b; scale = 1 + a)),
            ("piecewise thin", (b, a) -> thin(b, [1.2], [a, 0.9])),
            ("tilt", (b, a) -> tilt(b, -a)),
        )
        _push!(
            "Point masses $(label) logpdf and cdf",
            function (θ, x_eval)
                base = censored(
                    Normal(θ[1], θ[2]); lower = 0.0, upper = 2.5
                )
                d = wrap(base, θ[3])
                return logpdf(d, minimum(d)) + logpdf(d, x_eval) +
                    logpdf(d, maximum(d)) + cdf(d, minimum(d)) +
                    cdf(d, x_eval)
            end,
            [1.0, 1.0, 0.1], (Constant(1.0),)
        )
    end
    _push!(
        "Piecewise thinned Gamma mean",
        θ -> mean(thin(Gamma(θ[1], θ[2]), [θ[3]], [θ[4], 0.9])),
        [2.0, 1.0, 1.2, 0.4], ()
    )

    # Duck-typed leaves differentiate through affine, weight and modify.
    _push!(
        "Affine duck Uniform logpdf",
        (θ, x_eval) -> logpdf(
            affine(_DuckUniform(θ[1], θ[2]); scale = θ[3], shift = 0.5), x_eval
        ),
        [1.0, 3.0, 2.0], (Constant(4.5),)
    )
    _push!(
        "Weighted duck Uniform logpdf",
        (θ, x_eval) -> logpdf(weight(_DuckUniform(1.0, 3.0), θ[1]), x_eval),
        [2.5], (Constant(2.0),)
    )
    _push!(
        "Modified duck Exponential log-link logpdf",
        (θ, x_eval) -> logpdf(modify(_DuckExp(0.5), θ[1]), x_eval),
        [0.3], (Constant(2.0),)
    )

    # The SurvivalDistributions hazard family of a proportional-hazards law.
    for (nm, fn) in (
            ("hazard", hazard),
            ("loghazard", loghazard),
            ("cumhazard", cumhazard),
        )
        _push!(
            "Modified Exponential log-link $(nm)",
            (θ, x_eval) -> fn(
                modify(Exponential(2.0), θ[1]; link = log), x_eval
            ),
            [0.3], (Constant(1.5),)
        )
    end

    # A breakpoint at the support minimum, differentiated in the query.
    _push!(
        "Modified piecewise_effect breakpoint at the support minimum " *
            "logccdf wrt x",
        θ -> logccdf(
            modify(
                Exponential(2.0),
                piecewise_effect(; breaks = [0.0], multipliers = [1.0, 2.0]);
                link = log
            ), θ[1]
        ),
        [1.0], ()
    )

    # An event that never happens is recorded as the limit.
    seen(θ) = censored(thin(Normal(θ[1], θ[2]), θ[3]); upper = 40.0)
    for (name, f, x) in (
            ("logpdf below", logpdf, 35.0), ("logpdf at", logpdf, 40.0),
            ("quantile below", quantile, 0.4),
        )
        _push!(
            "Censored thinned Normal $name the limit",
            (θ, x) -> f(seen(θ), x), [30.0, 4.0, 0.7], (Constant(x),)
        )
    end

    # Exponential tilting: closed forms stay in their family, other bases take
    # a numeric normaliser and cdf (QuadGK).
    _push!(
        "Tilted Gamma closed-form logpdf",
        (θ, x_eval) -> logpdf(tilt(Gamma(θ[1], θ[2]), θ[3]), x_eval),
        [2.5, 2.0, -0.15], (Constant(3.0),)
    )
    _push!(
        "Tilted Normal closed-form cdf",
        (θ, x_eval) -> cdf(tilt(Normal(θ[1], θ[2]), θ[3]), x_eval),
        [1.0, 0.8, 0.3], (Constant(1.5),)
    )
    _push!(
        "Tilted LogNormal numeric normaliser logpdf",
        (θ, x_eval) -> logpdf(tilt(LogNormal(θ[1], θ[2]), θ[3]), x_eval),
        [1.0, 0.5, -0.15], (Constant(2.0),)
    )
    _push!(
        "Tilted Weibull numeric cdf",
        (θ, x_eval) -> cdf(tilt(Weibull(θ[1], θ[2]), θ[3]), x_eval),
        [2.0, 3.0, 0.1], (Constant(3.0),)
    )
    _push!(
        "Tilted Weibull numeric quantile",
        (θ, p) -> quantile(tilt(Weibull(θ[1], θ[2]), θ[3]), p),
        [2.0, 3.0, 0.1], (Constant(0.6),)
    )

    _push!(
        "Tilted shifted and scaled LogNormal logpdf",
        function (θ, x_eval)
            law = θ[4] * LogNormal(θ[1], θ[2]) + θ[5]
            return logpdf(tilt(law, θ[3]), x_eval)
        end,
        [1.0, 0.5, -0.15, 1.4, 0.3], (Constant(2.5),)
    )
    _push!(
        "Tilted Uniform logpdf at a zero rate",
        (θ, x_eval) -> logpdf(tilt(Uniform(θ[1], θ[2]), θ[3]), x_eval),
        [0.5, 3.0, 0.0], (Constant(2.0),)
    )
    _push!(
        "Tilted narrow LogNormal logpdf",
        (θ, x_eval) -> logpdf(tilt(LogNormal(θ[1], θ[2]), θ[3]), x_eval),
        [log(1000.0), 0.01, -0.5], (Constant(950.0),)
    )
    _push!(
        "Tilted LogNormal logpdf with times in the thousands",
        (θ, x_eval) -> logpdf(tilt(LogNormal(θ[1], θ[2]), θ[3]), x_eval),
        [log(1.0e4), 0.5, -0.002], (Constant(3000.0),)
    )
    _push!(
        "Tilted LogNormal ccdf with times in the thousands",
        (θ, x_eval) -> ccdf(tilt(LogNormal(θ[1], θ[2]), θ[3]), x_eval),
        [log(1.0e4), 0.5, -0.002], (Constant(3000.0),)
    )
    _push!(
        "Nested tilts of a LogNormal logpdf",
        (θ, x_eval) -> logpdf(
            tilt(tilt(LogNormal(θ[1], θ[2]), θ[3]), θ[4]), x_eval
        ),
        [1.0, 0.5, -0.3, 0.1], (Constant(2.0),)
    )
    _push!(
        "Tilted mixture with two separate peaks logpdf",
        (θ, x_eval) -> logpdf(
            tilt(
                MixtureModel(
                    [LogNormal(θ[1], 0.1), LogNormal(θ[2], 0.1)],
                    [0.95, 0.05]
                ), θ[3]
            ), x_eval
        ),
        [0.0, 3.0, -0.04], (Constant(1.1),)
    )
    # The density is infinite at the maximum.
    _push!(
        "Tilted Beta with an open end logpdf",
        (θ, x_eval) -> logpdf(tilt(Beta(θ[1], θ[2]), θ[3]), x_eval),
        [2.0, 0.5, -1.0], (Constant(0.4),)
    )
    _push!(
        "Tilted Beta with most mass at an end logpdf",
        (θ, x_eval) -> logpdf(tilt(Beta(θ[1], θ[2]), θ[3]), x_eval),
        [0.2, 0.05, -1.0], (Constant(0.4),)
    )
    _push!(
        "TimeThinned Beta with most mass at an end occurrence",
        θ -> occurrence_probability(
            thin(Beta(θ[1], θ[2]), t -> θ[3] * (1 + t))
        ),
        [2.0, 0.05, 0.4], ()
    )
    # The steps and their breaks are fitted, from equal steps and from others.
    fitted_steps(θ) = modify(
        Gamma(2.0, 1.0), piecewise_effect(;
            breaks = [θ[1], θ[2]], multipliers = [θ[3], θ[4], θ[5]]
        ); link = log
    )
    for (kind, θ) in (
            ("equal", [1.0, 2.0, 1.0, 1.0, 1.0]),
            ("fitted", [1.0, 2.0, 0.5, 0.8, 0.3]),
        )
        _push!(
            "Piecewise Gamma $kind steps mean",
            θ -> mean(fitted_steps(θ)), θ, ()
        )
        _push!(
            "Tilt of a piecewise Gamma $kind steps cdf",
            (θ, x) -> cdf(tilt(fitted_steps(θ), -0.2), x), θ, (Constant(1.7),)
        )
        _push!(
            "Function hazard over a piecewise Gamma $kind steps logccdf",
            (θ, xs) -> sum(
                logccdf(
                    modify(fitted_steps(θ), t -> 0.1 * t; link = identity), xs
                )
            ),
            θ, (Constant([0.5, 1.5, 2.7]),)
        )
    end
    # The probability of each day under a hazard with a step a day.
    for (name, f) in (("mass", mass), ("logmass", logmass))
        _push!(
            "Daily $name of a stepped hazard over an Exponential",
            (θ, breaks, days) -> begin
                d = modify(
                    Exponential(1.0),
                    piecewise_effect(; breaks, multipliers = θ)
                )
                sum(x -> f(d, x - 1, x), days)
            end,
            [0.01 + 0.01 * sin(t / 8) for t in 1:55],
            (Constant(collect(1.0:54.0)), Constant(collect(1.0:55.0)))
        )
    end
    # The mass left falls to 1e-235, and the first hazard is 1e-170. A
    # derivative that squares either is not a number.
    falling(rate, last_day) = [
        d == last_day ? exp(-rate * d) : exp(-rate * d) * -expm1(-rate)
            for d in 0:last_day
    ]
    wave(i) = sin(1.7 * i)
    _push!(
        "delay_hazard with a tiny tail",
        θ -> sum(
            h * wave(i) for (i, h) in
                enumerate(ModifiedDistributions.delay_hazard(falling(θ[1], 60)))
        ), [9.0], ()
    )
    _push!(
        "Hazard effects with a tiny tail",
        θ -> sum(
            log(p) * wave(i) for (i, p) in enumerate(
                    ModifiedDistributions.apply_hazard_effects(
                        falling(θ[1], 60), fill(θ[2], 61)
                    )
                ) if i < 10
        ), [9.0, -1.0], ()
    )
    # The rate is held below 2, as the hazard of a steeper law is too small for
    # its log to have a derivative.
    function late(θ)
        rate = 1.5 + 0.49 * sin(θ)
        p = [exp(-abs2((d - 10) * rate)) for d in 0:19]
        return p ./ sum(p)
    end
    _push!(
        "Hazard effects with a tiny first hazard",
        θ -> sum(
            log, ModifiedDistributions.apply_hazard_effects(
                late(θ[1]), fill(θ[2], 20)
            )[1:12]
        ), [1.3, -0.5], ()
    )
    # A fitted value at its bound still has a derivative.
    zero_steps(θ) = piecewise_effect(;
        breaks = [1.0, 2.0], multipliers = [θ[1], θ[2], θ[3]]
    )
    zero_law(θ) = modify(Gamma(2.0, 1.0), zero_steps(θ); link = log)
    zero_obs = [0.5, 1.5, 2.5]
    for (name, f) in (("ccdf", ccdf), ("pdf", pdf), ("logccdf", logccdf))
        _push!(
            "Piecewise Gamma with multipliers of zero $name",
            (θ, xs) -> sum(x -> f(zero_law(θ), x), xs),
            [0.5, 0.0, 0.0], (Constant(zero_obs),)
        )
    end
    # The mass held jumps when the last multiplier leaves zero, so that one is
    # not differentiated.
    _push!(
        "Piecewise Gamma with a last multiplier of zero occurrence",
        θ -> occurrence_probability(zero_law([θ[1], θ[2], 0.0])),
        [0.5, 0.8], ()
    )
    _push!(
        "Piecewise Gamma with a multiplier of zero mean",
        θ -> mean(zero_law(θ)), [0.5, 0.0, 0.3], ()
    )
    _push!(
        "Piecewise thin with a probability of zero pdf",
        (θ, xs) -> sum(
            x -> pdf(
                thin(Gamma(2.0, 1.0), [1.0, 2.0], [θ[1], θ[2], 1 - θ[2]]), x
            ), xs
        ),
        [0.2, 0.0], (Constant(zero_obs),)
    )
    for p in (0.0, 1.0)
        _push!(
            "Thin at a probability of $(Int(p)) logccdf",
            (θ, xs) -> sum(
                x -> logccdf(thin(Gamma(θ[2], 1.0), θ[1]), x), xs
            ),
            [p, 2.0], (Constant(zero_obs),)
        )
    end
    _push_moving_ends!(_push!)
    # Built in one place, which Enzyme in forward mode can get wrong.
    _push!(
        "Piecewise shifted Weibull with a fitted break pdf",
        (θ, x) -> pdf(
            modify(
                affine(Weibull(3.0, θ[1]); shift = θ[2]),
                piecewise_effect(; breaks = [θ[3]], multipliers = [0.5, 2.0])
            ), x
        ),
        [2.0, 0.3, 2.5], (Constant(3.0),)
    )
    _push!(
        "Tilted LogNormal numeric mean",
        θ -> mean(tilt(LogNormal(θ[1], θ[2]), θ[3])), [1.0, 0.5, -0.15], ()
    )
    _push!(
        "Modified gate Weibull window numeric mean",
        θ -> mean(gate(Weibull(θ[1], θ[2]), θ[3], θ[4])),
        [1.5, 2.0, 1.0, 3.0], ()
    )
    # The density is steep at an end of the support that moves.
    _push!(
        "Modified truncated Weibull numeric mean",
        θ -> mean(modify(truncated(Weibull(θ[1], 2.0); upper = θ[2]), θ[3])),
        [1.5, 3.0, 0.1], ()
    )
    _push!(
        "Callable effect over a shifted Weibull cdf",
        (θ, xs) -> sum(
            cdf(modify(affine(Weibull(1.05, θ[1]); shift = θ[2]), sin), xs)
        ), [2.0, 1.5], (Constant([2.0, 3.0, 3.0]),)
    )
    # The hazard is infinite at the start.
    _push!(
        "Callable effect over a shifted Gamma cdf",
        (θ, xs) -> sum(
            cdf(modify(affine(Gamma(0.4, θ[1]); shift = θ[2]), sin), xs)
        ), [2.0, 1.5], (Constant([2.0, 3.0, 3.0]),)
    )
    _push!(
        "Thinned by a function shifted Weibull occurrence_probability",
        θ -> occurrence_probability(
            thin(affine(Weibull(1.05, θ[1]); shift = θ[2]), t -> exp(-t))
        ), [2.0, 1.5], ()
    )
    _push!(
        "Modified Weibull numeric variance",
        θ -> var(modify(Weibull(θ[1], θ[2]), θ[3])), [1.5, 2.0, 0.3], ()
    )

    # Thinning by a detection probability that depends on the event time: the
    # mass and the cdf are numeric integrals (QuadGK).
    _push!(
        "TimeThinned LogNormal occurrence_probability",
        θ -> occurrence_probability(
            thin(LogNormal(θ[1], θ[2]), t -> θ[3] * exp(-0.1 * t))
        ),
        [1.0, 0.5, 0.9], ()
    )
    _push!(
        "TimeThinned narrow LogNormal occurrence_probability",
        θ -> occurrence_probability(
            thin(LogNormal(θ[1], θ[2]), t -> θ[3] * exp(-0.001 * t))
        ),
        [log(1000.0), 0.01, 0.9], ()
    )
    _push!(
        "TimeThinned LogNormal logpdf",
        (θ, x_eval) -> logpdf(
            thin(LogNormal(θ[1], θ[2]), t -> θ[3] * exp(-0.1 * t)), x_eval
        ),
        [1.0, 0.5, 0.9], (Constant(2.0),)
    )
    _push!(
        "TimeThinned LogNormal cdf",
        (θ, x_eval) -> cdf(
            thin(LogNormal(θ[1], θ[2]), t -> θ[3] * exp(-0.1 * t)), x_eval
        ),
        [1.0, 0.5, 0.9], (Constant(2.0),)
    )
    _push!(
        "TimeThinned Weibull quantile",
        (θ, q) -> quantile(
            thin(Weibull(θ[1], θ[2]), t -> θ[3] * exp(-0.1 * t)), q
        ),
        [2.0, 3.0, 0.9], (Constant(0.3),)
    )

    # The upper tail is integrated directly.
    _push!(
        "Tilted Weibull numeric ccdf",
        (θ, x_eval) -> ccdf(tilt(Weibull(θ[1], θ[2]), θ[3]), x_eval),
        [2.0, 3.0, 0.1], (Constant(3.0),)
    )
    _push!(
        "TimeThinned LogNormal ccdf",
        (θ, x_eval) -> ccdf(
            thin(LogNormal(θ[1], θ[2]), t -> θ[3] * exp(-0.1 * t)), x_eval
        ),
        [1.0, 0.5, 0.9], (Constant(2.0),)
    )

    # A time-thinned leaf inside a composed tree: a race and a mixture read its
    # model density, which carries the detection probability `p(t)`.
    _push!(
        "Compete TimeThinned Gamma cdf",
        (θ, x_eval) -> cdf(
            compete(
                :death => thin(Gamma(θ[1], θ[2]), t -> θ[3] * exp(-0.1 * t)),
                :recover => Gamma(3.0, 2.0)
            ), x_eval
        ),
        [2.0, 3.0, 0.9], (Constant(5.0),)
    )
    _push!(
        "Resolve TimeThinned Gamma logpdf",
        (θ, x_eval) -> logpdf(
            resolve(
                :a => (thin(Gamma(θ[1], θ[2]), t -> θ[3] * exp(-0.1 * t)), 0.3),
                :b => Gamma(2.0, 1.5)
            ), x_eval
        ),
        [2.0, 3.0, 0.9], (Constant(3.0),)
    )

    _push!(
        "Affine weighted Gamma logpdf",
        (θ, x_eval) -> logpdf(
            affine(weight(Gamma(θ[1], θ[2]), 3.0); scale = θ[3]), x_eval
        ),
        [2.0, 1.0, 2.0], (Constant(1.7),)
    )

    # A truncated wrapper stores its masses in the number type of the wrapper.
    for (label, wrap) in (
            ("affine", (d, c) -> affine(d; scale = c, shift = 0.3)),
            ("thinned tilt", (d, c) -> thin(tilt(d, -0.2 * c), 0.7)),
            ("gated", (d, c) -> gate(d, 0.5 * c, 3.0)),
        )
        _push!(
            "Truncated $(label) LogNormal logpdf",
            (θ, x_eval) -> logpdf(
                truncated_ad_safe(
                    wrap(LogNormal(θ[1], θ[2]), θ[3]); upper = 2.5
                ), x_eval
            ),
            [0.4, 0.6, 1.0], (Constant(1.4),)
        )
    end

    # A chain's observed total thinned by a detection probability: the convolved
    # density is integrated against `p(t)`.
    _push!(
        "TimeThinned Sequential observed-total cdf",
        (θ, x_eval) -> cdf(
            thin(
                sequential(:a => Gamma(θ[1], θ[2]), :b => LogNormal(0.5, 0.4)),
                t -> θ[3] * exp(-0.1 * t)
            ), x_eval
        ),
        [2.0, 1.0, 0.9], (Constant(4.0),)
    )

    return out
end

@doc raw"""
    backends()

The AD backends to test, as `(; name, backend)` named tuples. The names match
the `test/ad/scenarios.jl` test items.
"""
function backends()
    return [
        (name = "ForwardDiff", backend = AutoForwardDiff()),
        (
            name = "ReverseDiff (tape)",
            backend = AutoReverseDiff(compile = false),
        ),
        (
            name = "ReverseDiff (compiled)",
            backend = AutoReverseDiff(compile = true),
        ),
        (
            name = "Mooncake reverse",
            backend = AutoMooncake(config = nothing),
        ),
        (name = "Mooncake forward", backend = AutoMooncakeForward()),
        # Strict Enzyme: no runtime activity and no `function_annotation`,
        # because the differentiated functions capture no data (see
        # `scenarios`).
        (name = "Enzyme reverse", backend = AutoEnzyme(mode = Enzyme.Reverse)),
        (name = "Enzyme forward", backend = AutoEnzyme(mode = Enzyme.Forward)),
    ]
end

# Every integral with all that bounds it fitted at once: the scale, the start
# and the upper end of the base, and a break. The shape sets the density at the
# start: infinite, flat, steep or falling smoothly to zero. It is data, so a
# shape costs no compilation of its own.
function _push_moving_ends!(push)
    unbounded(θ, k) = affine(Weibull(k, θ[1]); shift = θ[2])
    base(θ, k) = truncated(unbounded(θ, k); upper = θ[3])
    steps(θ) = piecewise_effect(; breaks = [θ[4]], multipliers = [0.5, 2.0])
    wave(t) = 0.2 * sin(t)
    fading(t) = exp(-t / 5)
    θ = [2.0, 0.5, 4.0, 2.5]
    targets = (
        "log effect mean" => (θ, k) -> mean(modify(base(θ, k), 0.1)),
        "added effect mean" =>
            (θ, k) -> mean(modify(base(θ, k), -0.3; link = identity)),
        "tilted variance" => (θ, k) -> var(tilt(base(θ, k), 0.2)),
        "thinned mass" =>
            (θ, k) -> occurrence_probability(thin(base(θ, k), fading)),
        "callable effect cdf" =>
            (θ, k) -> cdf(modify(base(θ, k), wave), θ[4]),
        "stepped mean" => (θ, k) -> mean(modify(base(θ, k), steps(θ))),
        # The integral stops by itself only where nothing else ends it.
        "closing gate mean" =>
            (θ, k) -> mean(gate(unbounded(θ, k), 1.0, θ[4])),
        "callable effect over a gate cdf" =>
            (θ, k) -> cdf(modify(gate(base(θ, k), 1.0, θ[4]), wave), 2.0),
        "tilted quantile" => (θ, k) -> quantile(tilt(base(θ, k), 0.2), 0.4),
    )
    for (name, f) in targets, k in (0.5, 1.0, 1.05, 3.0)
        push("Moving ends, shape $k, $name", f, θ, (Constant(k),))
    end
    return nothing
end

@doc raw"""
Where to replay the compiled tapes of scenarios that are slow to record.

The break falls inside the support, before its start and past its upper end, so
the tape has to follow each of those choices.
"""
function replay_points()
    points = [
        [1.2, 0.9, 3.0, 2.0], [3.5, 0.1, 6.0, 4.5], [2.0, 1.5, 4.0, 1.0],
        [1.0, 0.5, 2.0, 3.0],
    ]
    chosen = Dict{String, Vector{Vector{Float64}}}()
    _push_moving_ends!((name, _...) -> chosen[name] = points)
    return chosen
end

"Scenario names broken on every backend."
broken_scenario_names() = String[]

"Per-backend broken scenario names (`Dict{String, Set{String}}`)."
backend_broken_scenarios() = Dict{String, Set{String}}()

"Per-backend scenario names too unstable to run at all."
backend_skip_scenarios() = Dict{String, Set{String}}()

# Scenarios with a parameter at the end of its range. Central differences step
# past the end, where there is no law.
const _AT_AN_END = r"(of zero (pdf|ccdf|logccdf|mean)|a probability of [01] )"

"What finite differences are taken of, for a scenario at the end of a range."
function reference_function_overrides()
    ends = filter(s -> occursin(_AT_AN_END, s.name), scenarios())
    return Dict{String, Function}(
        s.name => (θ, contexts...) -> _continued(s.f, s.x, θ, contexts...)
            for s in ends
    )
end

# `f`, continued past an end by the cubic through its values at the end and
# inside. Only values of the law itself are used, so this is a one-sided
# difference by another name, and still checks the reference against the law.
function _continued(f, start, θ, contexts...)
    i = findfirst(eachindex(θ)) do i
        (start[i] == 0 && θ[i] < 0) || (start[i] == 1 && θ[i] > 1)
    end
    i === nothing && return f(θ, contexts...)
    past = θ[i] - start[i]
    inside(k) = f(
        [j == i ? start[i] - k * past : θ[j] for j in eachindex(θ)],
        contexts...
    )
    return 4 * inside(0) - 6 * inside(1) + 4 * inside(2) - inside(3)
end

end # module ADFixtures
