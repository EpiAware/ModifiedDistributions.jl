@testitem "Convolved distributions: modifier verbs need no new methods" begin
    using Distributions
    using ConvolvedDistributions

    # Convolved / Difference are combined distributions, not modifiers, so
    # the modifier verbs need no new methods: both are univariate and the
    # constructors accept them directly.
    conv = convolved(Gamma(2.0, 1.0), LogNormal(0.5, 0.4))
    diff = difference(Gamma(2.0, 1.0), LogNormal(0.5, 0.4))
    x = 3.0

    for d in (conv, diff)
        wd = weight(d, 4.0)
        @test wd isa ModifiedDistributions.Weighted
        @test get_dist(wd) === d
        @test logpdf(wd, x) ≈ 4.0 * logpdf(d, x)
        @test pdf(wd, x) ≈ pdf(d, x)

        th = thin(d, 0.5)
        @test th isa ModifiedDistributions.Transformed
        @test get_dist(th) === d
        @test logpdf(th, x) ≈ log(0.5) + logpdf(d, x)
    end
end

@testitem "Convolved extension: modifiers as convolution components" begin
    using Distributions, QuadGK
    using ConvolvedDistributions
    using Random

    # An affine-transformed Gamma as a component takes the numeric
    # quadrature path.
    ag = affine(Gamma(2.0, 1.0); scale = 2.0, shift = 1.0)
    d = convolved(ag, Normal(0.0, 1.0))
    c = cdf(d, 6.0)
    @test cdf(d, 12.0) > c
    # The density is the slope of the CDF.
    @test pdf(d, 6.0) ≈ (cdf(d, 6.001) - cdf(d, 5.999)) / 0.002 rtol = 1.0e-4

    # The CDF tracks a Monte Carlo estimate of P(X <= 6).
    draws = rand(MersenneTwister(42), d, 20_000)
    @test c ≈ mean(draws .<= 6.0) atol = 0.02

    # affine(Normal) as an unbounded last component: the quadrature window
    # is picked by a quantile of the primal-reconstructed component.
    an = affine(Normal(0.0, 1.0); scale = 2.0, shift = 1.0)
    d2 = convolved(Gamma(2.0, 1.0), an)
    g, n = Gamma(2.0, 1.0), Normal(1.0, 2.0)
    @test cdf(d2, 4.0) ≈
        quadgk(u -> pdf(g, u) * cdf(n, 4.0 - u), 0, Inf)[1] rtol = 1.0e-6
    @test pdf(d2, 4.0) ≈
        quadgk(u -> pdf(g, u) * pdf(n, 4.0 - u), 0, Inf)[1] rtol = 1.0e-6
end

@testitem "Convolved extension: primal_distribution per modifier" begin
    using Distributions
    # The AD-safe hook family the wrappers extend lives in EpiAwareADTools.
    using ConvolvedDistributions
    using EpiAwareADTools: primal_distribution
    using ModifiedDistributions: Affine, Modified
    using ForwardDiff: Dual

    g = Gamma(2.0, 1.0)

    # Affine rebuilds itself around the primal inner distribution.
    a = affine(g; scale = 2.0, shift = 1.0)
    pa = primal_distribution(a)
    @test pa isa Affine
    @test pa.dist isa Gamma
    @test pa.scale == 2.0
    @test pa.shift == 1.0

    # Transformed and Weighted recurse to the inner distribution: the
    # forward op / likelihood weight never moves a quantile, so the primal
    # window component is the wrapped distribution itself.
    @test primal_distribution(thin(g, 0.3)) isa Gamma
    @test primal_distribution(weight(g, 2.0)) isa Gamma

    # Modified rebuilds with the primal base and effect, keeping the link.
    m = modify(g, 0.5)
    pm = primal_distribution(m)
    @test pm isa Modified
    @test pm.effect == 0.5
    @test quantile(pm, 0.5) ≈ quantile(m, 0.5)

    # Nested wrappers recurse all the way down.
    na = thin(affine(g; scale = 2.0), 0.3)
    @test primal_distribution(na) isa Affine

    # AD wrappers are stripped: a Dual-parameterised Affine reconstructs
    # with plain Float64 parameters everywhere.
    dg = Gamma(Dual(2.0, 1.0), Dual(1.0, 0.0))
    da = Affine(dg, Dual(2.0, 1.0), Dual(1.0, 0.0))
    pda = primal_distribution(da)
    @test params(pda.dist) === (2.0, 1.0)
    @test pda.scale === 2.0
    @test pda.shift === 1.0

    dm = Modified(dg, Dual(0.5, 1.0), ModifiedDistributions.LogLink)
    pdm = primal_distribution(dm)
    @test params(pdm.dist) === (2.0, 1.0)
    @test pdm.effect === 0.5
end

@testitem "Convolved extension: AD-safe survival family for Modified" begin
    using Distributions
    # The `*_ad_safe` methods for `Modified` extend the hook family that lives
    # in EpiAwareADTools.
    using ConvolvedDistributions
    using EpiAwareADTools: cdf_ad_safe, ccdf_ad_safe,
        logcdf_ad_safe, logccdf_ad_safe

    g = Gamma(2.0, 1.0)
    for m in (modify(g, 0.5), modify(g, 0.3; link = identity))
        for x in (0.5, 2.0, 5.0)
            @test logccdf_ad_safe(m, x) ≈ logccdf(m, x)
            @test ccdf_ad_safe(m, x) ≈ ccdf(m, x)
            @test cdf_ad_safe(m, x) ≈ cdf(m, x)
            @test logcdf_ad_safe(m, x) ≈ logcdf(m, x)
        end
        # At and below the support minimum the survival stays at one.
        @test logccdf_ad_safe(m, 0.0) == 0.0
        @test logccdf_ad_safe(m, -1.0) == 0.0
        @test cdf_ad_safe(m, -1.0) == 0.0
    end
end

@testitem "batched-evaluation traits for Convolved" begin
    using Distributions
    using ConvolvedDistributions

    conv = convolved(Gamma(2.0, 1.0), LogNormal(0.3, 0.4))
    # The traits route whole-batch evaluation of a wrapped Convolved
    # through its single-solve quadrature methods.
    @test ModifiedDistributions._has_batched_method(logpdf, conv)
    @test ModifiedDistributions._has_batched_method(
        Distributions.logpdf, conv
    )
    @test ModifiedDistributions._has_batched_method(Distributions.pdf, conv)
    @test ModifiedDistributions._has_batched_method(Distributions.cdf, conv)
    @test !ModifiedDistributions._has_batched_method(
        Distributions.logccdf, conv
    )

    # Batched scoring through a modifier matches the scalar map.
    xs = [1.0, 2.5, 4.0]
    d = affine(conv; scale = 2.0)
    # The batched quadrature shares one grid across the batch, so values
    # differ from per-point solves at ~1e-4 relative.
    @test logpdf(d, xs) ≈ map(x -> logpdf(d, x), xs) rtol = 1.0e-3
end
