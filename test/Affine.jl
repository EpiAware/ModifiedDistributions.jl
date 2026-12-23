@testitem "Affine constructor and validation" setup = [BaseDistFixture] begin
    using Distributions

    d = affine(base_dist(); scale = 2.0, shift = 1.0)
    @test d isa ModifiedDistributions.Affine
    @test d.scale == 2.0
    @test d.shift == 1.0

    # Defaults: identity transform.
    d0 = affine(Normal(0.0, 1.0))
    @test d0.scale == 1.0
    @test d0.shift == 0.0

    # Promotion of mixed scale/shift types.
    dm = affine(Gamma(2.0, 1.0); scale = 2, shift = 1.5)
    @test dm.scale isa Float64
    @test dm.shift isa Float64

    # scale must be positive. The message shows which check threw.
    @test_throws ArgumentError("scale must be positive") affine(
        Normal(0.0, 1.0); scale = 0.0
    )
    @test_throws ArgumentError("scale must be positive") affine(
        Normal(0.0, 1.0); scale = -1.0
    )
end

@testitem "Affine change-of-variables logpdf/cdf" setup = [BaseDistFixture] begin
    using Distributions

    inner = base_dist()
    d = affine(inner; scale = 2.0, shift = 1.0)
    for y in [2.0, 3.5, 5.0, 8.0]
        x = (y - 1.0) / 2.0
        @test logpdf(d, y) ≈ logpdf(inner, x) - log(2.0)
        @test pdf(d, y) ≈ pdf(inner, x) / 2.0
        @test cdf(d, y) ≈ cdf(inner, x)
        @test logcdf(d, y) ≈ logcdf(inner, x)
    end
end

@testitem "Affine matches Distributions affine specials" begin
    using Distributions

    # Shift-only of a Normal equals a relocated Normal.
    ds = affine(Normal(0.0, 1.0); shift = 3.0)
    ref_s = Normal(3.0, 1.0)
    for y in [2.5, 3.0, 3.5, 4.2]
        @test logpdf(ds, y) ≈ logpdf(ref_s, y)
        @test cdf(ds, y) ≈ cdf(ref_s, y)
    end

    # Scale-only of a Normal equals a rescaled Normal.
    dsc = affine(Normal(0.0, 1.0); scale = 2.5)
    ref_sc = Normal(0.0, 2.5)
    for y in [-1.0, 0.5, 1.7, 3.0]
        @test logpdf(dsc, y) ≈ logpdf(ref_sc, y)
        @test cdf(dsc, y) ≈ cdf(ref_sc, y)
    end
end

@testitem "Affine quantile, support, moments and params" begin
    using Distributions

    inner = Gamma(2.0, 1.5)
    d = affine(inner; scale = 3.0, shift = 2.0)

    for p in [0.1, 0.4, 0.9]
        @test quantile(d, p) ≈ 3.0 * quantile(inner, p) + 2.0
    end

    @test minimum(d) ≈ 3.0 * minimum(inner) + 2.0
    @test maximum(d) == Inf
    @test insupport(d, 2.5)
    @test !insupport(d, 1.0)

    @test mean(d) ≈ 3.0 * mean(inner) + 2.0
    @test var(d) ≈ 9.0 * var(inner)

    @test params(d) == (params(inner)..., 3.0, 2.0)
end

@testitem "Affine ccdf and logccdf via change of variables" begin
    using Distributions

    inner = Gamma(2.0, 1.5)
    d = affine(inner; scale = 3.0, shift = 2.0)
    for y in [3.0, 5.0, 9.0, 20.0]
        x = (y - 2.0) / 3.0
        @test ccdf(d, y) ≈ ccdf(inner, x)
        @test logccdf(d, y) ≈ logccdf(inner, x)
    end

    # Direct delegation keeps precision in the far upper tail, where the
    # generic 1 - cdf fallback underflows to zero on the log scale.
    dn = affine(Normal(0.0, 1.0); scale = 2.0, shift = 1.0)
    y_far = 1.0 + 2.0 * 40.0  # 40 inner standard deviations out
    @test isfinite(logccdf(dn, y_far))
    @test logccdf(dn, y_far) ≈ logccdf(Normal(0.0, 1.0), 40.0)
end

@testitem "Affine summary statistics via affine identities" begin
    using Distributions, Statistics

    inner = Gamma(2.0, 1.5)
    d = affine(inner; scale = 3.0, shift = 2.0)

    @test std(d) ≈ 3.0 * std(inner)
    @test median(d) ≈ 3.0 * median(inner) + 2.0
    @test mode(d) ≈ 3.0 * mode(inner) + 2.0
    @test skewness(d) == skewness(inner)
    @test kurtosis(d) == kurtosis(inner)
    @test entropy(d) ≈ entropy(inner) + log(3.0)

    # Cross-check against a Distributions affine special: a scaled and
    # shifted standard Normal is a relocated, rescaled Normal.
    dn = affine(Normal(0.0, 1.0); scale = 2.5, shift = 1.0)
    ref = Normal(1.0, 2.5)
    @test std(dn) ≈ std(ref)
    @test median(dn) ≈ median(ref)
    @test mode(dn) ≈ mode(ref)
    @test skewness(dn) == skewness(ref)
    @test kurtosis(dn) == kurtosis(ref)
    @test entropy(dn) ≈ entropy(ref)
end

@testitem "Affine over discrete distributions" begin
    using Distributions

    inner = Poisson(3.0)
    d = affine(inner; scale = 2.0, shift = 1.0)
    @test d isa DiscreteUnivariateDistribution

    # The pmf moves to the lattice shift .+ scale .* k without a Jacobian.
    for k in 0:10
        y = 2.0 * k + 1.0
        @test logpdf(d, y) ≈ logpdf(inner, k)
        @test pdf(d, y) ≈ pdf(inner, k)
    end

    # Off-lattice points carry no mass.
    @test logpdf(d, 2.0) == -Inf
    @test pdf(d, 2.0) == 0.0
    @test !insupport(d, 2.0)
    @test insupport(d, 3.0)

    # cdf / quantile / moments use the same affine identities as the
    # continuous case.
    @test cdf(d, 5.0) ≈ cdf(inner, 2)
    @test ccdf(d, 5.0) ≈ ccdf(inner, 2)
    @test quantile(d, 0.5) ≈ 2.0 * quantile(inner, 0.5) + 1.0
    @test mean(d) ≈ 2.0 * mean(inner) + 1.0
    @test var(d) ≈ 4.0 * var(inner)
    @test minimum(d) ≈ 1.0
    @test maximum(d) == Inf

    # Discrete entropy is invariant under a bijection (no log-Jacobian).
    @test entropy(d) ≈ entropy(inner)

    # Matches Distributions' own affine arithmetic on discrete distributions.
    ref = 2.0 * inner + 1.0
    ys = 1.0 .+ 2.0 .* (0:8)
    @test logpdf.(d, ys) ≈ logpdf.(ref, ys)
    @test cdf.(d, ys) ≈ cdf.(ref, ys)
end

@testitem "Affine value support follows the inner distribution" begin
    using Distributions

    @test affine(Normal(0.0, 1.0); scale = 2.0) isa
        ContinuousUnivariateDistribution
    @test affine(Poisson(2.0); scale = 2.0) isa DiscreteUnivariateDistribution
end

@testitem "Affine eltype and get_dist" setup = [BaseDistFixture] begin
    using Distributions
    using ConvolvedDistributions: get_dist_recursive

    inner = base_dist()
    d = affine(inner; scale = 2.0, shift = 1.0)
    @test eltype(d) == Float64
    @test get_dist(d) === inner
    @test get_dist_recursive(d) === inner
end

@testitem "Affine pdf integrates to one and matches cdf derivative" setup = [
    BaseDistFixture,
] begin
    using Distributions

    d = affine(base_dist(); scale = 2.0, shift = 1.0)

    ts = range(1.0, 80.0; length = 200_000)
    h = step(ts)
    integral = sum(pdf(d, t) for t in ts) * h
    @test isapprox(integral, 1.0; atol = 1.0e-3)

    y = 4.0
    ε = 1.0e-6
    fd = (cdf(d, y + ε) - cdf(d, y - ε)) / (2ε)
    @test isapprox(pdf(d, y), fd; rtol = 1.0e-4)
end

@testitem "Affine rand mean and quantile coverage" begin
    using Distributions, Random, Statistics

    rng = MersenneTwister(42)
    d = affine(Normal(1.0, 0.5); scale = 2.0, shift = 1.0)
    xs = rand(rng, d, 50_000)
    @test isapprox(mean(xs), mean(d); atol = 0.05)
    @test isapprox(std(xs), sqrt(var(d)); atol = 0.05)
end

@testitem "Affine batched vector observations" setup = [BaseDistFixture] begin
    using Distributions

    inner = base_dist()
    d = affine(inner; scale = 2.0, shift = 1.0)
    ys = [2.0, 3.5, 5.0, 8.0]

    # Per-point results equal the scalar map, with a stable eltype. A vector
    # observation on a modifier is per-point (vector result), unlike the
    # Product{Weighted} joint-scalar convention.
    for f in (logpdf, pdf, cdf, logcdf, ccdf, logccdf)
        batched = f(d, ys)
        @test batched ≈ map(y -> f(d, y), ys)
        @test batched isa Vector{Float64}
    end

    # Discrete inner: mass moves without the Jacobian; off-lattice points
    # score -Inf, mirroring the scalar discrete specialisation.
    dd = affine(Poisson(3.0); scale = 2.0)
    yd = [0.0, 2.0, 3.0, 4.0]
    batched_d = logpdf(dd, yd)
    @test batched_d ≈ map(y -> logpdf(dd, y), yd)
    @test batched_d[2] ≈ logpdf(Poisson(3.0), 1.0)
    @test batched_d[3] == -Inf
end

@testitem "Affine delegates a whole batch to the inner distribution" setup = [
    BaseDistFixture,
] begin
    using Distributions

    # A spy inner distribution counting scalar vs batched calls. When the
    # inner declares specialised batched methods (as a convolved
    # distribution's single-solve quadrature does), a vector observation
    # must reach it as one batched call, never as a per-point fan-out.
    struct SpyDist <: ContinuousUnivariateDistribution
        dist::LogNormal{Float64}
        nscalar::Base.RefValue{Int}
        nvector::Base.RefValue{Int}
    end
    SpyDist() = SpyDist(base_dist(), Ref(0), Ref(0))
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
    for f in (:cdf, :logcdf, :ccdf, :logccdf)
        @eval function ModifiedDistributions._has_batched_method(
                ::typeof(Distributions.$f), ::SpyDist
            )
            return true
        end
    end

    spy = SpyDist()
    d = affine(spy; scale = 2.0, shift = 1.0)
    ys = [2.0, 3.5, 5.0]
    for f in (logpdf, pdf, cdf, logcdf, ccdf, logccdf)
        f(d, ys)
    end
    @test spy.nscalar[] == 0
    @test spy.nvector[] == 6
end

@testitem "a rescaled count law keeps its draws on its grid" begin
    using Distributions, Random

    # Hours to days, and two steps in a row: dividing by the scale again does
    # not give back a whole number.
    laws = (
        affine(Poisson(3.0); scale = 1 / 24, shift = 0.5),
        affine(Poisson(200.0); scale = 1 / 24),
        affine(affine(Poisson(3.0); scale = 0.1, shift = 0.7); scale = 1 / 7),
        affine(Skellam(2.0, 3.0); scale = 0.1),
        affine(
            DiscreteNonParametric([0.1, 0.2, 0.7], [0.2, 0.3, 0.5]); scale = 0.3
        ),
    )
    for d in laws
        y = rand(Xoshiro(1), d, 1000)
        @test all(isfinite, logpdf.(d, y))
        @test all(isfinite, logpdf(d, y))
        @test all(insupport.(d, y))
    end

    # The cdf does not lose a step.
    d = affine(Poisson(3.0); scale = 0.1)
    for k in 0:10
        @test cdf(d, 0.1 * k) ≈ cdf(Poisson(3.0), k) rtol = 1.0e-12
        @test ccdf(d, k / 10) ≈ ccdf(Poisson(3.0), k) rtol = 1.0e-12
        @test logpdf(d, 0.1 * k) == logpdf(Poisson(3.0), k)
    end
    modified = modify(d, zeros(12); link = ModifiedDistributions.LogitLink)
    @test pdf(modified, 0.1 * 3) ≈ pdf(Poisson(3.0), 3)

    # A point that is truly off the grid has no mass.
    @test logpdf(d, 0.15) == -Inf
    @test logpdf(d, 0.3 * (1 + 1.0e-12)) == -Inf
    @test !insupport(d, 0.15)
end
