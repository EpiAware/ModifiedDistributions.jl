# Numeric cumulative-hazard path for `Modified` (ModifiedDistributionsQuadGKExt,
# #77b). The correctness anchor is that a CONSTANT callable effect, or a general
# link that is numerically the log/identity link, must reproduce the analytic
# closed forms through the quadrature path.

@testitem "QuadGK extension: loads with QuadGK" begin
    using QuadGK
    @test Base.get_extension(
        ModifiedDistributions,
        :ModifiedDistributionsQuadGKExt
    ) !== nothing
end

@testitem "QuadGK numeric path: constant callable ≡ log-link closed form" begin
    using Distributions
    using QuadGK

    base = Gamma(2.0, 1.5)
    β = 0.4
    closed = modify(base, β; link = log)          # analytic _LogModified
    numeric = modify(base, _ -> β; link = log)     # callable → numeric path

    for x in (0.5, 1.0, 2.5, 6.0)
        @test logccdf(numeric, x) ≈ logccdf(closed, x) rtol = 1.0e-6
        @test logpdf(numeric, x) ≈ logpdf(closed, x) rtol = 1.0e-6
        @test cdf(numeric, x) ≈ cdf(closed, x) rtol = 1.0e-6
        @test ccdf(numeric, x) ≈ ccdf(closed, x) rtol = 1.0e-6
    end
end

@testitem "QuadGK numeric path: constant callable ≡ identity closed form" begin
    using Distributions
    using QuadGK

    base = Gamma(2.0, 1.5)
    for β in (0.3, -0.2)                            # +ve and clamped -ve
        closed = modify(base, β; link = identity)  # analytic _IdentityModified
        numeric = modify(base, _ -> β; link = identity)

        for x in (0.5, 1.0, 2.5, 6.0)
            @test logccdf(numeric, x) ≈ logccdf(closed, x) rtol = 1.0e-5
            @test logpdf(numeric, x) ≈ logpdf(closed, x) rtol = 1.0e-5
        end
    end
end

@testitem "QuadGK numeric path: scalar general link (numeric branch)" begin
    using Distributions
    using QuadGK

    base = LogNormal(0.6, 0.5)
    β = -0.3
    # Distinct-typed closures for the log link: `hazard_link(log, exp)` is
    # type-identical to `LogLink` and would dispatch to the CLOSED FORM, so use
    # anonymous functions to force the scalar-general-link NUMERIC branch. The
    # maths is the log link, so it must still reproduce the closed form.
    ratelink = ModifiedDistributions.hazard_link(h -> log(h), z -> exp(z))
    numeric = modify(base, β; link = ratelink)
    closed = modify(base, β; link = log)

    @test numeric isa ModifiedDistributions.Modified
    # The numeric branch is genuinely exercised: the link is not `LogLink`.
    @test typeof(ratelink) !== typeof(ModifiedDistributions.LogLink)
    for x in (0.5, 1.0, 2.0, 4.0)
        @test logccdf(numeric, x) ≈ logccdf(closed, x) rtol = 1.0e-6
        @test logpdf(numeric, x) ≈ logpdf(closed, x) rtol = 1.0e-6
    end
end

@testitem "QuadGK numeric path: clamped callable matches closed form far out" begin
    using Distributions
    using QuadGK

    # A negative additive effect clamps the hazard, so the active band is
    # bounded and the law is defective (survival plateaus). Querying far past
    # the active band is the case where a bare quadgk silently returns 0; the
    # clamp-knot subdivision must reproduce the exact closed form there.
    base = LogNormal(1.5, 0.5)
    β = -0.4
    numeric = modify(base, _ -> β; link = identity)  # numeric, clamped
    closed = modify(base, β; link = identity)         # exact closed form

    for x in (2.0, 10.0, 50.0, 200.0, 500.0)
        closed_logccdf = logccdf(closed, x)
        @test logccdf(numeric, x) ≈ closed_logccdf rtol = 1.0e-4 atol = 1.0e-6
        @test cdf(numeric, x) ≈ cdf(closed, x) rtol = 1.0e-4 atol = 1.0e-8
    end
    # The plateau (defective mass) is well below one, not collapsed to zero.
    @test 0.0 < cdf(numeric, 1.0e4) < 1.0
end

@testitem "QuadGK numeric path: defective law quantile throws" begin
    using Distributions
    using QuadGK

    d = modify(LogNormal(1.5, 0.5), _ -> -0.4; link = identity)
    total = cdf(d, 1.0e4)
    @test total < 1
    # A quantile above the total mass is undefined and must throw, not return
    # Inf.
    @test_throws DomainError quantile(d, min(total + 0.3, 0.999))
    # A quantile within the mass still resolves.
    q = quantile(d, total / 2)
    @test cdf(d, q) ≈ total / 2 rtol = 1.0e-3
end

@testitem "QuadGK numeric path: quantile expands the bracket for a wide law" begin
    using Distributions
    using QuadGK

    # A clamped negative additive effect slows events, so the modified law is
    # wider than its base: the base quantile undershoots and the quantile's
    # doubling loop must expand the bracket to reach `p`.
    d = modify(LogNormal(1.5, 0.5), _ -> -0.4; link = identity)
    total = cdf(d, 1.0e4)
    p = 0.9 * total
    q = quantile(d, p)
    @test cdf(d, q) ≈ p rtol = 1.0e-3
    @test q > quantile(LogNormal(1.5, 0.5), p)   # bracket genuinely expanded
end

@testitem "QuadGK numeric path: base with nonzero support minimum" begin
    using Distributions
    using QuadGK

    base = Uniform(1.0, 3.0)              # support minimum m = 1
    numeric = modify(base, _ -> 0.5; link = log)
    closed = modify(base, 0.5; link = log)
    for x in (1.5, 2.0, 2.5)
        @test logccdf(numeric, x) ≈ logccdf(closed, x) rtol = 1.0e-6
        @test logpdf(numeric, x) ≈ logpdf(closed, x) rtol = 1.0e-6
    end
end

@testitem "QuadGK numeric path: time-varying effect is a proper law" begin
    using Distributions
    using QuadGK

    base = Gamma(3.0, 1.0)
    d = modify(base, t -> 0.15 * t; link = log)    # ramping proportional hazard

    # A proper density integrates to one, and the cdf is monotone in [0, 1].
    total, _ = quadgk(x -> pdf(d, x), 0.0, 60.0)
    @test total ≈ 1.0 rtol = 1.0e-4

    xs = 0.5:0.5:8.0
    cdfs = cdf.(Ref(d), xs)
    @test all(0 .<= cdfs .<= 1)
    @test issorted(cdfs)
    @test all(ccdf(d, x) ≈ 1 - cdf(d, x) for x in xs)

    # quantile inverts the cdf; a uniform draw round-trips.
    q = quantile(d, 0.7)
    @test cdf(d, q) ≈ 0.7 rtol = 1.0e-4
end

@testitem "QuadGK numeric path: :logit on a continuous base errors above one" begin
    using Distributions
    using LogExpFunctions: logit
    using QuadGK

    # LogitLink's `_logit` clamps to [1e-12, 1 - 1e-12], correct for the
    # discrete per-bin path (a genuine probability) but silently wrong here:
    # a base hazard above one is a rate, not a probability, so the continuous
    # numeric path must reject it rather than pin every out-of-domain rate to
    # the same clamped logit value.
    d = modify(LogNormal(0.0, 0.3), 0.5; link = logit)
    @test_throws DomainError logccdf(d, 5.0)
    @test_throws DomainError logpdf(d, 5.0)

    # A regime where the base hazard genuinely stays below one still
    # evaluates, and matches a from-scratch numeric cumulative hazard built
    # from the unclamped logit/logistic pair.
    base = LogNormal(3.0, 0.3)
    β = -0.2
    d2 = modify(base, β; link = logit)
    x = 5.0
    logistic(z) = inv(1 + exp(-z))
    hazard(u) = pdf(base, u) / ccdf(base, u)
    modhazard(u) = max(logistic(logit(hazard(u)) + β), 0.0)
    expected, _ = quadgk(modhazard, minimum(base), x)
    @test logccdf(d2, x) ≈ -expected rtol = 1.0e-6
end

@testitem "Numeric integrals find a narrow delay far from zero" begin
    using Distributions, QuadGK

    # A spread of 0.01% to 5% of the mean, so most of the range is empty.
    for s in (0.05, 0.01, 1.0e-4)
        base = LogNormal(log(1000.0), s)
        d = thin(base, t -> 0.5)
        @test occurrence_probability(d) ≈ 0.5 rtol = 1.0e-7
        @test cdf(d, 1000.0) ≈ 0.25 rtol = 1.0e-7
        @test ccdf(d, 1000.0) ≈ 0.75 rtol = 1.0e-7

        # No effect on the hazard leaves the base unchanged.
        same = modify(base, t -> 0.0; link = log)
        for x in quantile.(base, (0.1, 0.5, 0.9))
            @test cdf(same, x) ≈ cdf(base, x) rtol = 1.0e-7
        end
    end

    # A tilt of a LogNormal this narrow is close to one of a Normal, which
    # moves the mean by `rate * variance`.
    base = LogNormal(log(1000.0), 1.0e-4)
    @test quantile(tilt(base, -0.5), 0.5) ≈ 1000.0 - 0.5 * var(base) rtol =
        1.0e-8
end
