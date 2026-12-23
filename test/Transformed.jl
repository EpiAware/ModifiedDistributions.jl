@testitem "thin / cumulative construction and validation" setup = [
    BaseDistFixture,
] begin
    using ModifiedDistributions, Distributions

    d = thin(base_dist(), 0.3)
    @test d isa ModifiedDistributions.Transformed
    @test d.op isa ModifiedDistributions.ThinOp
    @test d.op.factor == 0.3
    @test get_dist(d) === base_dist()

    # thin probability must be in [0, 1]. The message shows
    # which check threw.
    @test_throws ArgumentError("thin probability must be in [0, 1]") thin(
        Normal(0.0, 1.0), -0.1
    )
    @test_throws ArgumentError("thin probability must be in [0, 1]") thin(
        Normal(0.0, 1.0), 1.5
    )
    @test thin(Normal(0.0, 1.0), 0.0).op.factor == 0.0
    @test thin(Normal(0.0, 1.0), 1.0).op.factor == 1.0

    # nothing threads through unchanged.
    base = Gamma(2.0, 1.0)

    c = cumulative(Gamma(2.0, 1.0))
    @test c isa ModifiedDistributions.Transformed
    @test c.op isa ModifiedDistributions.CumulativeOp
    @test get_dist(c) === Gamma(2.0, 1.0)

    # thin and cumulative are specialisations of the generic series_transform.
    g = series_transform(Gamma(2.0, 1.0), s -> 2.0 .* s)
    @test g isa ModifiedDistributions.Transformed
    @test logpdf(g, 2.0) == logpdf(Gamma(2.0, 1.0), 2.0)
end

@testitem "cumulative and series_transform are transparent to \
logpdf/cdf" setup = [
    BaseDistFixture,
] begin
    using ModifiedDistributions, Distributions

    inner = base_dist()
    for d in (cumulative(inner), series_transform(inner, s -> 0.5 .* s))
        for x in [0.5, 1.0, 2.0, 4.0]
            @test logpdf(d, x) == logpdf(inner, x)
            @test pdf(d, x) == pdf(inner, x)
            @test cdf(d, x) == cdf(inner, x)
            @test logcdf(d, x) == logcdf(inner, x)
            @test quantile(d, 0.4) == quantile(inner, 0.4)
        end
        @test minimum(d) == minimum(inner)
        @test maximum(d) == maximum(inner)
        @test mean(d) == mean(inner)
        @test var(d) == var(inner)
        @test std(d) == std(inner)
        @test median(d) == median(inner)
        @test mode(d) == mode(inner)
        @test skewness(d) == skewness(inner)
        @test kurtosis(d) == kurtosis(inner)
        @test entropy(d) == entropy(inner)
    end
end

@testitem "thin is a defective law" setup = [BaseDistFixture] begin
    using ModifiedDistributions, Distributions, Random

    inner = base_dist()
    p = 0.3
    d = thin(inner, p)

    # The mass is the thinning probability, and the cdf tops out there.
    @test occurrence_probability(d) == p
    @test is_defective(d)
    @test cdf(d, Inf) == p
    @test !is_defective(thin(inner, 1.0))

    # The density and cdf scale by p; the survival is 1 - p F.
    for x in [0.5, 1.0, 2.0, 4.0]
        @test pdf(d, x) ≈ p * pdf(inner, x)
        @test logpdf(d, x) ≈ log(p) + logpdf(inner, x)
        @test cdf(d, x) ≈ p * cdf(inner, x)
        @test logcdf(d, x) ≈ log(p) + logcdf(inner, x)
        @test ccdf(d, x) ≈ 1 - p * cdf(inner, x)
        @test logccdf(d, x) ≈ log(1 - p * cdf(inner, x))
    end
    xs = [0.5, 2.0, 4.0]
    @test cdf(d, xs) ≈ p .* cdf.(inner, xs)
    @test logpdf(d, xs) ≈ log(p) .+ logpdf.(inner, xs)
    @test ccdf(d, xs) ≈ 1 .- p .* cdf.(inner, xs)

    # The quantile exists up to the mass and is the inner quantile of q / p.
    @test quantile(d, 0.1) ≈ quantile(inner, 0.1 / p)
    @test_throws DomainError quantile(d, 0.5)
    for lp in (-0.05, -0.2)
        @test logccdf(d, invlogccdf(d, lp)) ≈ lp
    end
    @test_throws DomainError invlogccdf(d, log1p(-p))
    @test invlogccdf(thin(inner, 1.0), -1.0) == invlogccdf(inner, -1.0)

    # A draw is missing with probability 1 - p, so a batch holds missing.
    xs = rand(MersenneTwister(1), d, 20_000)
    @test eltype(xs) == Union{Missing, Float64}
    @test count(ismissing, xs) / length(xs) ≈ 1 - p atol = 0.02
    @test all(isfinite, skipmissing(xs))
    @test rand(MersenneTwister(1), thin(inner, 1.0), 3) isa Vector{Float64}

    # Nested thins multiply, and thin of a defective law multiplies its mass.
    @test occurrence_probability(thin(thin(inner, 0.5), 0.4)) ≈ 0.2
    gated = gate(inner, 1.0, 5.0)
    @test occurrence_probability(thin(gated, 0.5)) ≈
        0.5 * occurrence_probability(gated)

    # The statistics are those of the event given that it occurs.
    @test mean(d) == mean(inner)
    @test minimum(d) == minimum(inner)
end

@testitem "forward transforms delegate sampling" setup = [
    BaseDistFixture,
] begin
    using ModifiedDistributions, Distributions, Random

    inner = base_dist()
    d = cumulative(inner)

    # sampler delegates to the inner distribution's sampler, so draws match
    # the inner distribution's draws for the same seed.
    @test rand(MersenneTwister(7), sampler(d), 5) ==
        rand(MersenneTwister(7), sampler(inner), 5)
    @test rand(MersenneTwister(7), d, 5) == rand(MersenneTwister(7), inner, 5)

    # eltype follows the inner distribution, so batch sampling allocates a
    # concretely typed array (regression: Vector{Any} broke rand(rng, d, n)).
    @test eltype(typeof(d)) == eltype(typeof(inner))
    @test rand(MersenneTwister(7), d, 5) isa Vector{Float64}
end

@testitem "forward transforms surface op params and get_dist" begin
    using ModifiedDistributions, Distributions
    using ConvolvedDistributions: get_dist_recursive

    inner = Gamma(2.0, 1.0)
    d = thin(inner, 0.3)
    # thin factor surfaces in params after the inner params.
    @test params(d) == (params(inner)..., 0.3)
    @test get_dist(d) === inner
    @test get_dist_recursive(d) === inner

    # cumulative op is pure, so params is just the inner params.
    c = cumulative(inner)
    @test params(c) == params(inner)
end

@testitem "forward ops apply to a series via _apply_forward_ops" begin
    using ModifiedDistributions, Distributions

    series = [1.0, 2.0, 3.0, 4.0]

    # thin scales.
    _, ops = ModifiedDistributions._peel_forward(thin(Gamma(2.0, 1.0), 0.5))
    @test ModifiedDistributions._apply_forward_ops(series, ops) ≈ 0.5 .* series

    # cumulative accumulates.
    _, opsc = ModifiedDistributions._peel_forward(cumulative(Gamma(2.0, 1.0)))
    accumulated = ModifiedDistributions._apply_forward_ops(series, opsc)
    @test accumulated == cumsum(series)

    # a non-transform distribution has no ops.
    inner, noop = ModifiedDistributions._peel_forward(Gamma(2.0, 1.0))
    @test inner === Gamma(2.0, 1.0)
    @test noop == ()

    # nested transforms peel to the inner distribution, ops in order.
    base = Gamma(2.0, 1.0)
    nested = cumulative(thin(base, 0.5))
    peeled, nested_ops = ModifiedDistributions._peel_forward(nested)
    @test peeled === base
    @test ModifiedDistributions._apply_forward_ops(series, nested_ops) ==
        cumsum(0.5 .* series)
end

@testitem "Transformed batched vector observations" begin
    using Distributions

    inner = Gamma(2.0, 1.0)
    xs = [0.5, 1.0, 2.5]

    # Per-point results equal the scalar map, with a stable eltype. A vector
    # observation on a modifier is per-point (vector result), unlike the
    # Product{Weighted} joint-scalar convention.
    for d in (
            thin(inner, 0.3), cumulative(inner),
            series_transform(inner, s -> 2.0 .* s),
        )
        for f in (logpdf, pdf, cdf, logcdf, ccdf, logccdf)
            batched = f(d, xs)
            @test batched ≈ map(x -> f(d, x), xs)
            @test batched isa Vector{Float64}
        end
    end
end

@testitem "Transformed delegates a whole batch to the inner distribution" begin
    using Distributions

    # A spy inner distribution counting scalar vs batched calls. Forward
    # transforms are transparent, so when the inner declares specialised
    # batched methods a vector observation must delegate to it as one
    # batched call per function.
    struct SpyDist <: ContinuousUnivariateDistribution
        dist::Gamma{Float64}
        nscalar::Base.RefValue{Int}
        nvector::Base.RefValue{Int}
    end
    SpyDist() = SpyDist(Gamma(2.0, 1.0), Ref(0), Ref(0))
    Distributions.maximum(d::SpyDist) = maximum(d.dist)
    for f in (:pdf, :logpdf, :cdf, :logcdf, :ccdf, :logccdf)
        @eval function Distributions.$f(d::SpyDist, x::Real)
            d.nscalar[] += 1
            return Distributions.$f(d.dist, x)
        end
        @eval function Distributions.$f(
                d::SpyDist, x::AbstractVector{<:Real}
            )
            d.nvector[] += 1
            return map(Base.Fix1(Distributions.$f, d.dist), x)
        end
    end
    function ModifiedDistributions._has_batched_method(
            ::typeof(Distributions.logpdf), ::SpyDist
        )
        return true
    end
    for f in (:pdf, :cdf, :logcdf, :ccdf, :logccdf)
        @eval function ModifiedDistributions._has_batched_method(
                ::typeof(Distributions.$f), ::SpyDist
            )
            return true
        end
    end

    spy = SpyDist()
    d = thin(spy, 0.3)
    xs = [0.5, 1.0, 2.5]
    for f in (logpdf, pdf, cdf, logcdf, ccdf, logccdf)
        f(d, xs)
    end
    @test spy.nscalar[] == 0
    @test spy.nvector[] == 6
end

@testitem "scalar rand delegates to the inner distribution" begin
    using Distributions, Random

    d = thin(Gamma(2.0, 1.0), 0.3)
    draw = rand(MersenneTwister(3), d)
    @test draw isa Real
    @test draw > 0
end

@testitem "value support propagates through Transformed" setup = [
    BaseDistFixture,
] begin
    using ModifiedDistributions, Distributions
    using Distributions: value_support

    # A continuous inner distribution yields a Continuous Transformed; a
    # discrete inner yields a Discrete one, rather than the erased
    # `ValueSupport`. This keeps modifier nesting order-independent.
    dc = thin(base_dist(), 0.3)
    @test value_support(typeof(dc)) === Continuous
    @test dc isa ContinuousUnivariateDistribution

    dd = thin(Poisson(3.0), 0.3)
    @test value_support(typeof(dd)) === Discrete
    @test dd isa DiscreteUnivariateDistribution

    @test value_support(typeof(cumulative(Gamma(2.0, 1.0)))) === Continuous
    @test value_support(typeof(cumulative(Poisson(3.0)))) === Discrete

    # Nesting preserves the inner support: a Modified (continuous-only)
    # accepts a thinned continuous base.
    nested = modify(thin(base_dist(), 0.3), 0.5)
    @test nested isa ModifiedDistributions.Modified
    @test value_support(typeof(nested)) === Continuous
end

@testitem "effective_intensity at an empty path reads a thin node's declared \
factor" begin
    using ModifiedDistributions, Distributions

    node = thin(Gamma(2.0, 1.0), 0.3)
    @test effective_intensity(node, ()) == 0.3
    @test effective_intensity(node, ()) ===
        ModifiedDistributions.get_factor(node)

    # A node with no factor errors clearly rather than returning a default,
    # distinguishing this branch from the composed-tree error raised below.
    no_factor_msg = ArgumentError(
        "no declared intensity: only a `thin(d, p)` node (a `Transformed` " *
            "carrying a thin factor) has a declared factor"
    )
    @test_throws no_factor_msg effective_intensity(Gamma(2.0, 1.0), ())

    # A Transformed carrying a non-thin op (cumulative / a bare callable) has
    # no declared factor either.
    @test_throws no_factor_msg effective_intensity(
        cumulative(Gamma(2.0, 1.0)), ()
    )
    @test_throws no_factor_msg effective_intensity(
        series_transform(Gamma(2.0, 1.0), s -> 0.5 .* s), ()
    )
end

@testitem "effective_intensity base case: an empty path reads the node \
itself" begin
    using ModifiedDistributions, Distributions

    node = thin(Gamma(2.0, 1.0), 0.3)
    @test effective_intensity(node, ()) == 0.3

    # A non-empty path needs a composed tree (ComposedDistributions loaded);
    # without it this errors clearly rather than silently misreading, with a
    # message distinct from the no-declared-factor error above.
    @test_throws ArgumentError(
        "effective_intensity(tree, path) with a non-empty path needs a " *
            "composed tree to descend; load ComposedDistributions.jl (`using " *
            "ComposedDistributions`), which teaches this function to walk a " *
            "Sequential/Parallel/Resolve/Compete/Choose tree"
    ) effective_intensity(
        node, (:death,)
    )
end

@testitem "thin_factors lists every thin layer, outermost first" begin
    using ModifiedDistributions, Distributions
    using ModifiedDistributions: thin_factors

    g = Gamma(2.0, 1.0)
    @test thin_factors(g) == ()
    @test thin_factors(thin(g, 0.4)) == (0.4,)
    @test thin_factors(thin(thin(g, 0.4), 0.7)) == (0.7, 0.4)

    # Other wrappers are peeled through, in layer order.
    wrapped = affine(
        weight(thin(modify(thin(g, 0.2), 0.3), 0.5), 2.0); scale = 2.0
    )
    @test thin_factors(wrapped) == (0.5, 0.2)

    # The empty and single-layer cases infer concretely.
    @test @inferred(thin_factors(thin(thin(g, 0.4), 0.7))) == (0.7, 0.4)
    @test @inferred(thin_factors(g)) == ()
end

@testitem "is_defective: a thin law and anything wrapping one is \
defective" begin
    using ModifiedDistributions, Distributions

    base = Gamma(2.0, 1.0)
    thinned = thin(base, 0.4)
    @test is_defective(thinned)
    @test occurrence_probability(thinned) ≈ 0.4

    # Wrappers forward the mass of the law they wrap.
    @test is_defective(affine(thinned; scale = 2.0))
    @test is_defective(weight(thinned, 2.0))
    @test is_defective(cumulative(thinned))
    @test occurrence_probability(affine(thinned; scale = 2.0)) ≈ 0.4

    # Nested thins multiply, and a factor of one leaves the law proper.
    nested = thin(thin(base, 0.5), 0.6)
    @test is_defective(nested)
    @test occurrence_probability(nested) ≈ 0.3
    @test !is_defective(thin(base, 1.0))
    @test !is_defective(affine(thin(base, 1.0); scale = 2.0))
    @test !is_defective(base)
end

@testitem "every way of sampling a thinned law respects the thinning" begin
    using Distributions, Random

    d = thin(Exponential(1.0), 0.5)
    n = 4_000
    observed(xs) = count(!ismissing, xs) / n
    @test observed(rand(Xoshiro(1), d, n)) ≈ 0.5 atol = 0.03
    @test observed(rand(Xoshiro(1), sampler(d), n)) ≈ 0.5 atol = 0.03
    # A `Float64` array cannot hold a draw that never happened.
    @test_throws MethodError rand!(Xoshiro(1), d, zeros(100))
    @test rand!(Xoshiro(1), thin(Exponential(1.0), 1.0), zeros(100)) isa
        Vector{Float64}
end

@testitem "a thinned law past the end of its support has a gradient" begin
    using Distributions, ForwardDiff

    law(θ) = thin(truncated(Normal(θ[1], 1.0); lower = 0.0, upper = 2.5), θ[2])
    θ = [1.0, 0.6]
    for x in (2.5, 10.0)
        @test logccdf(law(θ), x) ≈ log(0.4)
        @test ForwardDiff.gradient(z -> logccdf(law(z), x), θ) ≈ [0, -2.5]
    end
    xs = [1.0, 10.0]
    @test logccdf(law(θ), xs) ≈ map(x -> logccdf(law(θ), x), xs)
    @test ForwardDiff.gradient(z -> sum(logccdf(law(z), xs)), θ) ≈
        ForwardDiff.gradient(z -> sum(x -> logccdf(law(z), x), xs), θ)
end
