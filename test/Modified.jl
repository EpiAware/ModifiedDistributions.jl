@testitem "Modified constructor and link normalisation" begin
    using Distributions
    using LogExpFunctions: logit

    base = LogNormal(1.5, 0.5)

    # Default link is the log (proportional hazards) link.
    d = modify(base, 0.5)
    @test d isa ModifiedDistributions.Modified
    @test d.link === ModifiedDistributions.LogLink
    @test d.effect == 0.5

    # The functions `log`, `identity` and `logit` normalise onto the named
    # links.
    @test modify(base, 0.5; link = log).link ===
        ModifiedDistributions.LogLink
    @test modify(base, 0.5; link = identity).link ===
        ModifiedDistributions.IdentityLink
    @test modify(
        base, 0.5; link = ModifiedDistributions.LogLink
    ).link ===
        ModifiedDistributions.LogLink

    # Anything else is not a link and throws, symbols included.
    @test_throws "ArgumentError: unknown link cloglog" modify(
        base, 0.5; link = :cloglog
    )
    @test_throws "ArgumentError: unknown link log" modify(
        base, 0.5; link = :log
    )

    # A discrete base with a scalar effect is rejected: the discrete path needs
    # a per-bin vector effect.
    @test_throws "ArgumentError: a discrete base distribution requires" modify(
        Poisson(3.0), 0.5
    )

    # A per-bin vector effect on a continuous base is rejected.
    @test_throws "ArgumentError: a per-bin vector effect requires" modify(
        base, [0.1, 0.2, 0.3]
    )

    # A continuous base needs a scalar `Real` or a callable effect; any other
    # type (here a tuple) is rejected clearly at construction.
    @test_throws "got effect::Tuple{Float64, Float64}" modify(base, (0.1, 0.2))

    # Negative additive (identity link) effects take the clamped closed form.
    dneg = modify(base, -0.1; link = identity)
    @test dneg isa ModifiedDistributions.Modified
    @test ModifiedDistributions.get_effect(dneg) == -0.1

    # A callable effect on a continuous base constructs (its evaluation is the
    # numeric quadrature path); get_effect returns the callable.
    fx = t -> 0.1 * t
    dcall = modify(base, fx)
    @test dcall isa ModifiedDistributions.Modified
    @test ModifiedDistributions.get_effect(dcall) === fx

    # General links on a continuous base take the
    # numeric cumulative-hazard path.
    @test modify(base, 0.5; link = logit) isa ModifiedDistributions.Modified
    @test modify(base, 0.5; link = ModifiedDistributions.LogitLink) isa
        ModifiedDistributions.Modified
    cloglog = ModifiedDistributions.hazard_link(
        h -> log(-log1p(-h)), eta -> -expm1(-exp(eta))
    )
    @test cloglog isa ModifiedDistributions.HazardLink
    # The wrapped pair is a genuine link/inverse: it round-trips.
    for h in (0.1, 0.3, 0.6, 0.9)
        @test cloglog.invlink(cloglog.g(h)) ≈ h
    end
    @test modify(base, 0.5; link = cloglog) isa ModifiedDistributions.Modified

    # A discrete base accepts a per-bin vector effect under ANY link (the
    # per-bin reconstruction is link-agnostic and needs no numeric integration).
    disc = DiscreteNonParametric(collect(0:4), fill(0.2, 5))
    for lk in (logit, log, identity, cloglog)
        @test modify(disc, fill(0.1, 5); link = lk) isa
            ModifiedDistributions.Modified
    end

    # A per-bin vector on a discrete base makes the Modified a discrete
    # univariate distribution (value support propagates from the base).
    @test modify(disc, fill(0.1, 5)) isa UnivariateDistribution{Discrete}
    @test modify(base, 0.5) isa UnivariateDistribution{Continuous}
end

@testitem "Modified support, params, get_dist and nothing passthrough" begin
    using Distributions
    using ConvolvedDistributions: get_dist_recursive

    base = LogNormal(1.5, 0.5)
    d = modify(base, 0.5)

    @test get_dist(d) === base
    @test get_dist_recursive(d) === base
    @test minimum(d) == minimum(base)
    @test maximum(d) == maximum(base)
    @test insupport(d, 1.0)
    @test !insupport(d, -1.0)
    @test params(d) == (params(base)..., 0.5)
    @test eltype(d) == Float64

    # `nothing` means "no modification": the base flows through unchanged.
end

@testitem "Modified log link proportional-hazards identities" begin
    using Distributions

    bases = (LogNormal(1.5, 0.5), Gamma(2.0, 1.5), Weibull(1.5, 2.0))
    for base in bases, beta in (-0.7, 0.5, 1.2)

        theta = exp(beta)
        d = modify(base, beta)
        for x in (0.5, 1.0, 2.0, 4.0, 8.0)
            @test ccdf(d, x) ≈ ccdf(base, x)^theta
            @test logccdf(d, x) ≈ theta * logccdf(base, x)
            @test logpdf(d, x) ≈
                beta + logpdf(base, x) +
                (theta - 1) * logccdf(base, x)
            @test pdf(d, x) ≈ exp(logpdf(d, x))
            @test cdf(d, x) + ccdf(d, x) ≈ 1.0
            # atol guards the deep upper tail where logcdf is ~ -1e-12 and
            # the two routes differ only in floating-point cancellation.
            @test logcdf(d, x) ≈ log(cdf(d, x)) atol = 1.0e-10
        end
    end
end

@testitem "Modified zero effect reproduces the base" begin
    using Distributions

    base = Gamma(2.0, 1.5)
    for link in (log, identity)
        d = modify(base, 0.0; link = link)
        @test d isa ModifiedDistributions.Modified
        for x in (0.5, 1.0, 2.5, 6.0)
            @test logpdf(d, x) ≈ logpdf(base, x)
            @test logccdf(d, x) ≈ logccdf(base, x)
            @test cdf(d, x) ≈ cdf(base, x)
        end
    end
end

@testitem "Modified identity link additive-hazards identities" begin
    using Distributions

    for base in (LogNormal(1.0, 0.5), Weibull(1.5, 2.0))
        for beta in (0.1, 0.3, 1.0)
            d = modify(base, beta; link = identity)
            for x in (0.5, 1.0, 2.0, 4.0)
                @test logccdf(d, x) ≈ logccdf(base, x) - beta * x
                h = exp(logpdf(base, x) - logccdf(base, x))
                @test logpdf(d, x) ≈
                    log(h + beta) + logccdf(base, x) - beta * x
                @test pdf(d, x) ≈ exp(logpdf(d, x))
                @test cdf(d, x) + ccdf(d, x) ≈ 1.0
            end
        end
    end
end

@testitem "Modified identity link accrues hazard from support minimum" begin
    using Distributions

    # A base whose support starts above zero: the additive hazard accrues
    # from the support minimum m, logccdf*(x) = logccdf(x) - beta * (x - m),
    # so survival is continuous at m and the density integrates to one.
    base = Uniform(1.0, 3.0)
    beta = 0.4
    d = modify(base, beta; link = identity)
    @test ccdf(d, 1.0 + 1.0e-10) ≈ 1.0 atol = 1.0e-8
    @test logccdf(d, 2.0) ≈ logccdf(base, 2.0) - beta * (2.0 - 1.0)
    @test cdf(d, 3.0) ≈ 1.0
    xs = range(1.0, 3.0; length = 21)
    @test issorted(cdf.(d, xs))
    for p in (0.05, 0.25, 0.5, 0.75, 0.95)
        @test cdf(d, quantile(d, p)) ≈ p atol = 1.0e-8
    end

    # The density integrates to one over the support.
    ts = range(1.0, 3.0; length = 200_000)
    h = step(ts)
    integral = sum(pdf(d, t) for t in ts) * h
    @test isapprox(integral, 1.0; atol = 1.0e-3)

    # Bases without a finite lower support bound are rejected.
    @test_throws "finite lower support bound" modify(
        Normal(0.0, 1.0), 0.5; link = identity
    )

    # Regression: for a base with minimum zero the accrual reduces to
    # beta * x, anchoring the m = 0 specialisation.
    e = Exponential(2.0)
    de = modify(e, 0.3; link = identity)
    for x in (0.5, 1.0, 2.0)
        @test logccdf(de, x) ≈ logccdf(e, x) - 0.3 * x
    end
end

@testitem "Modified quantile and cdf round trip" begin
    using Distributions

    base = Weibull(1.5, 2.0)
    cases = (
        (log, 0.8), (log, -0.5), (log, 0.0),
        (identity, 0.4), (identity, 0.0),
    )
    for (link, beta) in cases
        d = modify(base, beta; link = link)
        for p in (0.05, 0.25, 0.5, 0.75, 0.95, 0.99)
            @test cdf(d, quantile(d, p)) ≈ p atol = 1.0e-8
        end
    end
end

@testitem "Modified rand matches cdf empirically" begin
    using Distributions, Random, Statistics

    rng = MersenneTwister(42)
    d = modify(LogNormal(1.0, 0.5), 0.7)
    xs = rand(rng, d, 50_000)
    for q in (1.0, 2.0, 3.0, 5.0)
        @test isapprox(mean(xs .<= q), cdf(d, q); atol = 0.01)
    end

    di = modify(LogNormal(1.0, 0.5), 0.3; link = identity)
    ys = rand(rng, di, 20_000)
    for q in (1.0, 2.0, 4.0)
        @test isapprox(mean(ys .<= q), cdf(di, q); atol = 0.015)
    end
end

@testitem "Modified batched vector observations" begin
    using Distributions

    xs = [0.5, 1.5, 3.0]

    # Per-point results equal the scalar map on both analytic paths, with a
    # stable eltype. A vector observation on a modifier is per-point (vector
    # result), unlike the Product{Weighted} joint-scalar convention.
    for d in (
            modify(LogNormal(1.5, 0.5), -log(2.0)),
            modify(Exponential(1.0), 0.2; link = identity),
        )
        for f in (logpdf, pdf, cdf, logcdf, ccdf, logccdf)
            batched = f(d, xs)
            @test batched ≈ map(x -> f(d, x), xs)
            @test batched isa Vector{Float64}
        end
    end
end

@testitem "Modified callable effect evaluates via the numeric path" begin
    using Distributions

    base = LogNormal(1.5, 0.5)
    effect = t -> 0.1 * t

    # The base hazard h(u) = f(u)/S(u), computed independently of the
    # package's own `_base_hazard`.
    function ref_hazard(dist, u)
        logS = logccdf(dist, u)
        return isfinite(logS) ? exp(logpdf(dist, u) - logS) : Inf
    end

    # A brute-force trapezoidal reference for the modified log-survival,
    # matching the general formula in the `Modified` docstring,
    # H*(t) = ∫ₘᵗ max(g⁻¹(g(h(u)) + effect(u)), 0) du, with plain arithmetic
    # rather than the package's own quadrature path.
    function brute_logccdf(dist, eff, g, ginv, x; n = 200_000)
        m = minimum(dist)
        x <= m && return 0.0
        us = range(m, x; length = n)
        du = step(us)
        acc = 0.0
        for u in us
            hstar = max(ginv(g(ref_hazard(dist, u)) + eff(u)), 0.0)
            acc += hstar * du
        end
        return -acc
    end

    # A callable effect on a continuous base is a time-varying hazard whose
    # cumulative-hazard integral has no closed form, so it takes the numeric
    # path. Construction succeeds;
    # get_effect returns the callable; params drops it (a callable carries no
    # numeric parameters).
    for (link, g, ginv) in ((log, log, exp), (identity, identity, identity))
        d = modify(base, effect; link = link)
        @test d isa ModifiedDistributions.Modified
        @test ModifiedDistributions.get_effect(d)(2.0) ≈ 0.2
        @test params(d) == params(base)
        # Below the support survival is one; in-support evaluation matches the
        # brute-force reference, and the identity pdf(x) = h*(x) S*(x) holds
        # exactly by the definition of the hazard.
        @test logccdf(d, 0.0) == 0.0
        ref = brute_logccdf(base, effect, g, ginv, 2.0)
        @test logccdf(d, 2.0) ≈ ref atol = 1.0e-4
        @test cdf(d, 2.0) ≈ 1 - ccdf(d, 2.0)
        hstar2 = max(ginv(g(ref_hazard(base, 2.0)) + effect(2.0)), 0.0)
        @test pdf(d, 2.0) ≈ hstar2 * ccdf(d, 2.0)
    end
end

@testitem "Modified negative additive effect stays a valid clamped law" begin
    using Distributions

    # An additive-hazard model is only valid where h(t) + β >= 0. For a negative
    # β the raw hazard can go below zero near the origin, so the modified hazard
    # is clamped to max(h + β, 0). logpdf, logccdf and cdf must use that clamped
    # hazard and stay mutually consistent and monotone.
    bases = (LogNormal(1.5, 0.5), Weibull(2.0, 3.0))
    betas = (-0.1, -0.4, 0.2)
    grid = collect(0.0:0.25:12.0)

    for b in bases, beta in betas

        d = modify(b, beta; link = identity)
        cdfs = cdf.(Ref(d), grid)
        @test all(c -> -1.0e-10 <= c <= 1 + 1.0e-10, cdfs)
        @test all(diff(cdfs) .>= -1.0e-10)
        for x in grid
            @test cdf(d, x) + ccdf(d, x) ≈ 1
            @test pdf(d, x) >= -1.0e-12
        end
    end

    # The closed-form clamped cumulative hazard matches a fine brute-force
    # trapezoidal integral of max(h(u) + β, 0), so the survival is exact.
    function brute_cumhazard(base, beta, x; n = 400_000)
        m = minimum(base)
        x <= m && return 0.0
        us = range(m, x; length = n)
        du = step(us)
        acc = 0.0
        for u in us
            logS = logccdf(base, u)
            h = isfinite(logS) ? exp(logpdf(base, u) - logS) : Inf
            acc += max(h + beta, 0.0) * du
        end
        return acc
    end
    for (b, beta) in ((LogNormal(1.5, 0.5), -0.2), (Weibull(2.0, 3.0), -0.3))
        d = modify(b, beta; link = identity)
        for x in (1.0, 2.0, 4.0, 6.0)
            @test -logccdf(d, x) ≈ brute_cumhazard(b, beta, x) atol = 3.0e-3
        end
    end
end

@testitem "Modified identity closed form cdf stays monotone far past the \
active clamp band" begin
    using Distributions

    # The clamp-knot scan stops at a deep base quantile, so a far-out x does not
    # make its step too coarse to find the band where the hazard clears the
    # clamp level.
    d = modify(LogNormal(1.5, 0.5), -0.4; link = identity)
    c500 = cdf(d, 500.0)
    @test c500 ≈ 0.042346 atol = 1.0e-5
    @test cdf(d, 1.0e4) ≈ c500 atol = 1.0e-8
    @test cdf(d, 1.0e6) ≈ c500 atol = 1.0e-8
    @test cdf(d, 1.0e4) >= c500 - 1.0e-10
    @test cdf(d, 1.0e6) >= c500 - 1.0e-10
end

@testitem "Modified negative additive defective law quantile throws" begin
    using Distributions

    # A LogNormal hazard peaks then decays, so a strong negative additive effect
    # clamps most of the hazard away and leaves the law sub-stochastic: its cdf
    # converges below one, so a high-probability quantile is undefined and must
    # throw rather than return a garbage bracket.
    d = modify(LogNormal(1.5, 0.5), -0.4; link = identity)
    total = cdf(d, 500.0)
    @test 0.0 < total < 1.0
    @test_throws DomainError quantile(d, 0.99)
    @test_throws DomainError quantile(d, min(total + 0.2, 0.999))

    # Below the total mass the quantile is well defined and round-trips against
    # the same clamped cdf.
    plo = total / 2
    @test cdf(d, quantile(d, plo)) ≈ plo atol = 1.0e-6

    # A proper (non-defective) negative-additive law round-trips at all p.
    dp = modify(Weibull(2.0, 3.0), -0.1; link = identity)
    for p in (0.1, 0.25, 0.5, 0.75, 0.9)
        @test cdf(dp, quantile(dp, p)) ≈ p atol = 1.0e-6
    end
end

@testitem "Modified discrete per-bin reporting-hazard reconstruction" begin
    using Distributions
    using LogExpFunctions: logit

    # A discretised, truncated LogNormal delay as a plain discrete distribution
    # over the integer grid 0:(n-1).
    n = 11
    trunc = truncated(LogNormal(1.5, 0.5); upper = Float64(n) - 0.5)
    raw = [pdf(trunc, Float64(g)) for g in 0:(n - 1)]
    probs = raw ./ sum(raw)
    ic = DiscreteNonParametric(collect(0:(n - 1)), probs)
    base_pmf = [pdf(ic, Float64(g)) for g in 0:(n - 1)]
    effects = collect(range(-0.5, 0.5; length = n))

    # The logit-link discrete path equals `apply_hazard_effects` lifted onto the
    # distribution.
    m = modify(ic, effects; link = logit)
    mpmf = [pdf(m, Float64(b)) for b in 0:(n - 1)]
    ref = ModifiedDistributions.apply_hazard_effects(base_pmf, effects)
    @test mpmf ≈ ref
    @test sum(mpmf) ≈ 1.0

    # The reconstruction sums to one for ANY link (the final-bin hazard is
    # pinned to one, so the reconstructed masses telescope to one), and the cdf
    # accumulates the pmf and is complementary. An additive effect has to leave
    # room in each bin.
    room = 0.2 .* (1 .- ModifiedDistributions.delay_hazard(base_pmf))
    for (link, change) in (
            (logit, effects), (log, effects), (identity, room),
            (ModifiedDistributions.hazard_link(h -> h, e -> e), room),
        )
        mm = modify(ic, change; link = link)
        @test sum(pdf(mm, Float64(b)) for b in 0:(n - 1)) ≈ 1.0
        @test cdf(mm, 4.0) + ccdf(mm, 4.0) ≈ 1.0
        @test cdf(mm, 4.0) ≈ sum(pdf(mm, Float64(b)) for b in 0:4)
        # Outside the grid: pdf zero, cdf saturates.
        @test pdf(mm, -1.0) == 0.0
        @test cdf(mm, -1.0) == 0.0
        @test cdf(mm, Float64(n)) ≈ 1.0
    end

    # The logit link keeps each bin's hazard between 0 and 1 for any effect, so
    # logpdf and logccdf are the logs of the pmf and survival.
    ml = modify(ic, effects; link = logit)
    for b in 0:(n - 1)
        @test pdf(ml, Float64(b)) >= 0
    end
    @test logpdf(ml, 2.0) ≈ log(pdf(ml, 2.0))
    @test logccdf(ml, 3.0) ≈ log(ccdf(ml, 3.0))

    # Zero effect reconstructs the baseline hazard with the final-bin
    # maximum-delay constraint; the first n-1 bins match the raw masses.
    m0 = modify(ic, zeros(n); link = logit)
    m0pmf = [pdf(m0, Float64(b)) for b in 0:(n - 1)]
    @test m0pmf[1:(n - 1)] ≈ base_pmf[1:(n - 1)]
    @test sum(m0pmf) ≈ 1.0

    # rand returns grid points and roughly tracks the PMF.
    using Random
    rng = MersenneTwister(1)
    samples = [rand(rng, m) for _ in 1:20000]
    @test all(s -> s in 0.0:1.0:Float64(n - 1), samples)
    @test count(==(0.0), samples) / 20000 ≈ mpmf[1] atol = 1.0e-2
end

@testitem "Modified reporting-hazard vector helpers round-trip" begin
    using Distributions

    # delay_hazard and hazard_to_pmf are inverse maps; the final-bin hazard is
    # pinned to one so the reconstructed PMF sums to one.
    pmf = [0.2, 0.3, 0.3, 0.2]
    h = ModifiedDistributions.delay_hazard(pmf)
    @test h[end] == 1.0
    @test ModifiedDistributions.hazard_to_pmf(h) ≈ pmf
    @test sum(ModifiedDistributions.hazard_to_pmf(h)) ≈ 1.0

    # A zero effect leaves the PMF unchanged (up to the max-delay constraint).
    @test ModifiedDistributions.apply_hazard_effects(pmf, zeros(4)) ≈ pmf

    # Mismatched lengths throw.
    @test_throws DimensionMismatch ModifiedDistributions.apply_hazard_effects(
        pmf, [0.1, 0.2]
    )
end

@testitem "Modified effect surface: scalar vs callable vs vector" begin
    using Distributions

    base = LogNormal(1.5, 0.5)
    disc = DiscreteNonParametric(collect(0:4), fill(0.2, 5))

    # Each effect kind constructs on the right base under both closed-form
    # links, and evaluates to the value the modification implies, not merely
    # the right type.
    dlog = modify(base, 0.5; link = log)
    @test dlog isa UnivariateDistribution{Continuous}
    @test logccdf(dlog, 2.0) ≈ exp(0.5) * logccdf(base, 2.0)

    did = modify(base, 0.3; link = identity)
    @test did isa UnivariateDistribution{Continuous}
    @test logccdf(did, 2.0) ≈ logccdf(base, 2.0) - 0.3 * 2.0

    # A constant callable effect still takes the numeric quadrature path
    # but β(t) = 0.5 for all t is the same proportional-hazards model
    # as the scalar effect 0.5, so the two must agree.
    dcall = modify(base, t -> 0.5; link = log)
    @test dcall isa UnivariateDistribution{Continuous}
    @test logccdf(dcall, 2.0) ≈ logccdf(dlog, 2.0) atol = 1.0e-6

    # Discrete per-bin vector effects under both links reconstruct the exact
    # PMF given by hazard -> link -> add -> invlink -> PMF, computed here with
    # plain arithmetic rather than by calling into the package itself.
    function ref_modified_pmf(pmf, effects, glink, ginv)
        n = length(pmf)
        surv = 1.0
        h = zeros(n)
        for d in 1:n
            h[d] = surv > 0 ? pmf[d] / surv : 1.0
            surv -= pmf[d]
        end
        h[n] = 1.0
        hstar = [d == n ? 1.0 : ginv(glink(h[d]) + effects[d]) for d in 1:n]
        p = zeros(n)
        surv2 = 1.0
        for d in 1:n
            p[d] = surv2 * hstar[d]
            surv2 -= p[d]
        end
        return p
    end

    effects = fill(0.2, 5)
    base_pmf = [pdf(disc, Float64(b)) for b in 0:4]
    for (link, glink, ginv) in (
            (log, log, exp), (identity, identity, identity),
        )
        dd = modify(disc, effects; link = link)
        @test dd isa UnivariateDistribution{Discrete}
        ref = ref_modified_pmf(base_pmf, effects, glink, ginv)
        got = [pdf(dd, Float64(b)) for b in 0:4]
        @test got ≈ ref
    end
end

@testitem "Modified occurrence_probability and is_defective: proper laws \
are never defective" begin
    using Distributions
    using LogExpFunctions: logit

    # Proportional hazards (log link): S* = S^θ, θ = exp(β) > 0, always decays
    # to zero. Never defective regardless of the sign of β.
    for beta in (-0.5, 0.0, 0.7)
        d = modify(LogNormal(1.5, 0.5), beta; link = log)
        @test occurrence_probability(d) == 1.0
        @test !is_defective(d)
    end

    # Additive hazards (identity link) with a non-negative effect only adds
    # hazard. Never defective.
    for beta in (0.0, 0.3, 1.2)
        d = modify(Weibull(2.0, 3.0), beta; link = identity)
        @test occurrence_probability(d) == 1.0
        @test !is_defective(d)
    end

    # Discrete per-bin reporting hazard: the final-bin hazard is pinned to
    # one, so the reconstructed PMF always sums to one. Never defective.
    grid = collect(0:4)
    base = DiscreteNonParametric(grid, fill(0.2, 5))
    for beta in (fill(0.3, 5), fill(-0.9, 5))
        d = modify(base, beta; link = logit)
        @test occurrence_probability(d) == 1.0
        @test !is_defective(d)
    end
end

@testitem "Modified occurrence_probability and is_defective: negative \
additive clamp" begin
    using Distributions

    # A strong negative additive effect on a LogNormal (peaked, then decaying
    # hazard) clamps most of the hazard away and leaves the law sub-stochastic:
    # matches the plateaued cdf already exercised by the quantile-throws test.
    d = modify(LogNormal(1.5, 0.5), -0.4; link = identity)
    @test occurrence_probability(d) ≈ 0.042346 atol = 1.0e-5
    @test is_defective(d)

    # The complementary ccdf reports the same deficit consistently: as x grows
    # the residual survival converges to 1 - occurrence_probability(d).
    @test ccdf(d, 1.0e6) ≈ 1 - occurrence_probability(d) atol = 1.0e-8
    @test cdf(d, 1.0e6) ≈ occurrence_probability(d) atol = 1.0e-8

    # A mild negative effect on a monotone-decreasing (Exponential) hazard
    # never clamps away all the mass permanently: still proper.
    dp = modify(Weibull(2.0, 3.0), -0.1; link = identity)
    @test occurrence_probability(dp) ≈ 1.0 atol = 1.0e-6
    @test !is_defective(dp)

    # A base with a finite upper support bound is evaluated exactly at that
    # bound rather than by numeric cap search.
    trunc_base = truncated(LogNormal(1.5, 0.5); upper = 10.0)
    dt = modify(trunc_base, -0.4; link = identity)
    @test occurrence_probability(dt) ≈ cdf(dt, 10.0)
end

@testitem "Modified occurrence_probability and is_defective: numeric \
cumulative-hazard path" begin
    using Distributions

    # A callable effect takes the numeric path (_NumericModified) rather than
    # the identity-link closed form, even for a constant callable, since the
    # dispatch is on the effect's type. A constant negative callable therefore
    # exercises occurrence_probability/is_defective through
    # _defective_occurrence_probability the same way the closed-form identity
    # path does, and must agree with it.
    base = LogNormal(1.5, 0.5)
    d_numeric = modify(base, t -> -0.4; link = identity)
    d_closed = modify(base, -0.4; link = identity)
    @test occurrence_probability(d_numeric) ≈
        occurrence_probability(d_closed) atol = 1.0e-6
    @test is_defective(d_numeric)
    @test ccdf(d_numeric, 1.0e6) ≈
        1 - occurrence_probability(d_numeric) atol = 1.0e-8

    # A callable effect that never drives the hazard negative stays proper.
    d_proper = modify(base, t -> 0.1 * t; link = identity)
    @test occurrence_probability(d_proper) ≈ 1.0 atol = 1.0e-6
    @test !is_defective(d_proper)
end

@testitem "piecewise_effect validation" begin
    using ModifiedDistributions, Distributions

    # One more multiplier than breaks is required.
    @test_throws "needs one more multiplier than breakpoints" piecewise_effect(;
        breaks = [1.0], multipliers = [1.0]
    )
    @test_throws "needs one more multiplier than breakpoints" piecewise_effect(;
        breaks = [1.0, 3.0], multipliers = [1.0]
    )

    # Breakpoints must be strictly increasing.
    @test_throws "breakpoints must be strictly increasing" piecewise_effect(;
        breaks = [1.0, 1.0], multipliers = [1.0, 2.0, 0.5]
    )
    @test_throws "breakpoints must be strictly increasing" piecewise_effect(;
        breaks = [3.0, 1.0], multipliers = [1.0, 2.0, 0.5]
    )

    # Multipliers must be non-negative.
    @test_throws "multipliers must be non-negative" piecewise_effect(;
        breaks = [1.0, 3.0], multipliers = [1.0, -2.0, 0.5]
    )

    pe = piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5])
    @test pe isa ModifiedDistributions.PiecewiseEffect
    @test pe.breaks == [1.0, 3.0]
    @test pe.multipliers == [1.0, 2.0, 0.5]

    # A single global multiplier (no breaks) is a valid degenerate case.
    pe0 = piecewise_effect(; breaks = Float64[], multipliers = [2.0])
    @test pe0.breaks == Float64[]
end

@testitem "modify with a PiecewiseEffect only pairs with the log link" begin
    using Distributions
    using LogExpFunctions: logit

    base = Weibull(1.5, 2.0)
    pe = piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5])
    d = modify(base, pe; link = ModifiedDistributions.LogLink)
    @test d isa ModifiedDistributions.Modified
    @test d isa UnivariateDistribution{Continuous}

    @test_throws "only pairs with the log link" modify(
        base, pe; link = ModifiedDistributions.IdentityLink
    )
    @test_throws "only pairs with the log link" modify(
        base, pe; link = logit
    )
    @test_throws "only pairs with the log link" modify(
        base, pe; link = identity
    )
end

@testitem "piecewise-modified closed form matches a brute-force cumulative \
hazard" begin
    using Distributions

    base = Weibull(1.5, 2.0)
    breaks = [1.0, 3.0]
    multipliers = [1.0, 2.0, 0.5]
    d = modify(
        base, piecewise_effect(; breaks, multipliers);
        link = ModifiedDistributions.LogLink
    )

    function brute_cumhazard(base, breaks, multipliers, x; n = 400_000)
        m = minimum(base)
        x <= m && return 0.0
        us = range(m, x; length = n)
        du = step(us)
        acc = 0.0
        for u in us
            logS = logccdf(base, u)
            h = isfinite(logS) ? exp(logpdf(base, u) - logS) : Inf
            idx = searchsortedlast(breaks, u) + 1
            acc += multipliers[idx] * h * du
        end
        return acc
    end

    for x in (0.5, 1.0, 1.5, 2.5, 3.0, 5.0)
        @test -logccdf(d, x) ≈
            brute_cumhazard(base, breaks, multipliers, x) atol = 3.0e-3
    end
end

@testitem "piecewise-modified segment boundary is right-continuous" begin
    using Distributions

    base = Weibull(1.5, 2.0)
    # Hazard off before t=1, on (multiplier 1) from t=1 onward. The breakpoint
    # value itself uses the upper segment's multiplier.
    d = modify(
        base, piecewise_effect(; breaks = [1.0], multipliers = [0.0, 1.0]);
        link = ModifiedDistributions.LogLink
    )

    # Survival is continuous at the breakpoint (only the HAZARD jumps): no
    # time has yet passed inside the new segment exactly at t=1.0.
    @test ccdf(d, 0.999) ≈ 1.0
    @test ccdf(d, 1.0) ≈ 1.0
    # But the density already reflects the upper segment's multiplier there,
    # and survival strictly decreases immediately afterward.
    @test pdf(d, 1.0) > 0
    @test ccdf(d, 1.0 + 1.0e-6) < 1.0
end

@testitem "piecewise-modified pdf/cdf/ccdf are consistent, monotone and \
proper" begin
    using Distributions

    base = Weibull(1.5, 2.0)
    d = modify(
        base,
        piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5]);
        link = ModifiedDistributions.LogLink
    )
    grid = collect(0.0:0.25:8.0)
    cdfs = cdf.(Ref(d), grid)
    @test all(c -> -1.0e-10 <= c <= 1 + 1.0e-10, cdfs)
    @test all(diff(cdfs) .>= -1.0e-10)
    for x in grid
        @test cdf(d, x) + ccdf(d, x) ≈ 1
        @test pdf(d, x) >= -1.0e-12
    end

    # A nonzero trailing multiplier keeps the law proper (the base's own
    # hazard integral still diverges past the last break).
    @test occurrence_probability(d) ≈ 1.0 atol = 1.0e-6
    @test !is_defective(d)
end

@testitem "piecewise-modified quantile/rand round-trip for a proper law" begin
    using Distributions, Random

    base = Weibull(1.5, 2.0)
    d = modify(
        base,
        piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5]);
        link = ModifiedDistributions.LogLink
    )
    for p in (0.1, 0.25, 0.5, 0.75, 0.9)
        @test cdf(d, quantile(d, p)) ≈ p atol = 1.0e-6
    end
    rng = MersenneTwister(1)
    draws = [rand(rng, d) for _ in 1:1000]
    @test all(isfinite, draws)
end

@testitem "gate produces a defective law reading through \
occurrence_probability/is_defective" begin
    using Distributions

    base = Weibull(1.5, 2.0)
    g = gate(base, 1.0, 3.0)
    @test g isa ModifiedDistributions.Modified
    @test is_defective(g)

    # Survival is one before the window opens.
    @test ccdf(g, 0.999) ≈ 1.0

    # Inside the window it matches the base's own hazard restarted from
    # the cumulative hazard at `opens`.
    expected_mid = exp(-(-logccdf(base, 2.0) - (-logccdf(base, 1.0))))
    @test ccdf(g, 2.0) ≈ expected_mid

    # Flat thereafter: the residual "never occurred" mass.
    residual = ccdf(g, 3.0)
    @test ccdf(g, 10.0) ≈ residual atol = 1.0e-10
    @test ccdf(g, 1.0e6) ≈ residual atol = 1.0e-8
    @test occurrence_probability(g) ≈ 1 - residual atol = 1.0e-10

    # A quantile beyond the total mass is undefined and throws.
    @test_throws DomainError quantile(
        g, min(occurrence_probability(g) + 0.05, 0.999)
    )
    # Below the total mass it round-trips against the same defective cdf.
    plo = occurrence_probability(g) / 2
    @test cdf(g, quantile(g, plo)) ≈ plo atol = 1.0e-6

    @test_throws "gate needs opens < closes" gate(base, 3.0, 1.0)
    @test_throws "gate needs opens < closes" gate(base, 1.0, 1.0)
end

@testitem "piecewise-modified boundary, support, params, and degenerate \
edge cases" begin
    using Distributions

    base = Weibull(1.5, 2.0)
    pe = piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5])
    d = modify(base, pe; link = ModifiedDistributions.LogLink)

    # params surfaces the base parameters only.
    @test params(d) == params(base)

    # Segment indexing is right-continuous at each breakpoint.
    @test ModifiedDistributions._piecewise_segment(pe.breaks, 0.5) == 1
    @test ModifiedDistributions._piecewise_segment(pe.breaks, 1.0) == 2
    @test ModifiedDistributions._piecewise_segment(pe.breaks, 2.0) == 2
    @test ModifiedDistributions._piecewise_segment(pe.breaks, 3.0) == 3

    # Out-of-support queries return unit survival and -Inf log-density.
    @test logccdf(d, -1.0) == 0.0
    @test logccdf(d, 0.0) == 0.0
    @test logpdf(d, -1.0) == -Inf
    @test pdf(d, -1.0) == 0.0

    # Zero-multiplier segments have zero density outside the active window.
    g = gate(base, 1.0, 3.0)
    @test logpdf(g, 0.5) == -Inf
    @test pdf(g, 0.5) == 0.0
    @test logpdf(g, 5.0) == -Inf
    @test pdf(g, 5.0) == 0.0

    # Quantile endpoints and domain validation.
    @test quantile(d, 0.0) == float(minimum(d))
    @test quantile(d, 1.0) == float(maximum(d))
    @test_throws DomainError quantile(d, -0.1)
    @test_throws DomainError quantile(d, 1.1)

    # Empty breaks with zero multiplier has zero total mass; nonzero matches
    # the scalar log link.
    d_zero = modify(
        base, piecewise_effect(; breaks = Float64[], multipliers = [0.0]);
        link = ModifiedDistributions.LogLink
    )
    @test occurrence_probability(d_zero) == 0.0
    @test is_defective(d_zero)

    d_const = modify(
        base, piecewise_effect(; breaks = Float64[], multipliers = [2.0]);
        link = ModifiedDistributions.LogLink
    )
    d_scalar = modify(base, log(2.0); link = ModifiedDistributions.LogLink)
    for x in (0.5, 1.5, 3.0)
        @test logccdf(d_const, x) ≈ logccdf(d_scalar, x)
        @test logpdf(d_const, x) ≈ logpdf(d_scalar, x)
    end
end

@testitem "Modified invlogccdf across analytic, numeric, discrete, and \
wrapped forms" begin
    using Distributions
    using LogExpFunctions: logit

    bases = (Exponential(2.0), LogNormal(1.0, 0.5), Weibull(2.0, 3.0))
    for b in bases
        for (link, beta) in ((log, 0.6), (log, -0.5), (identity, 0.4))
            d = modify(b, beta; link = link)
            @test invlogccdf(d, 0.0) == float(minimum(d))
            @test invlogccdf(d, -Inf) == float(maximum(d))
            @test_throws DomainError invlogccdf(d, 0.1)
            @test_throws DomainError invlogccdf(d, NaN)
            # Include deep upper tails (-100, -1000) where 1 - exp(lp)
            # underflows.
            for lp in (-0.2, -1.5, -10.0, -100.0, -1000.0)
                x = invlogccdf(d, lp)
                @test isfinite(x)
                @test logccdf(d, x) ≈ lp atol = 1.0e-6 rtol = 1.0e-6
            end
        end
    end

    # Bounded-support additive & numeric invlogccdf stays <= maximum(d).
    db = modify(Uniform(1.0, 3.0), 0.3; link = identity)
    for lp in (-0.2, -2.0, -20.0)
        x = invlogccdf(db, lp)
        @test 1.0 <= x <= 3.0
        @test logccdf(db, x) ≈ lp atol = 1.0e-6
    end

    # Defective laws throw ArgumentError when -lp exceeds limiting total hazard.
    ddef = modify(LogNormal(1.5, 0.5), -0.4; link = identity)
    lim_lp = log(1 - occurrence_probability(ddef))
    @test_throws DomainError invlogccdf(ddef, lim_lp - 0.5)
    @test_throws DomainError invlogccdf(ddef, -Inf)
    @test logccdf(ddef, invlogccdf(ddef, lim_lp / 2)) ≈ lim_lp / 2 atol = 1.0e-6

    # Numeric path (callable effect) invlogccdf + bounded/defective check.
    dnum = modify(Gamma(2.0, 1.5), t -> 0.15 * t; link = log)
    for lp in (-0.5, -3.0, -10.0)
        x = invlogccdf(dnum, lp)
        @test logccdf(dnum, x) ≈ lp atol = 1.0e-5
    end
    dnum_def = modify(LogNormal(1.5, 0.5), _ -> -0.4; link = identity)
    @test_throws DomainError invlogccdf(dnum_def, -2.0)

    # Discrete per-bin reporting hazard invlogccdf matches
    # DiscreteNonParametric.
    disc = DiscreteNonParametric(collect(0:4), [0.1, 0.2, 0.3, 0.25, 0.15])
    dm = modify(disc, [0.3, -0.2, 0.1, 0.0, 0.0]; link = logit)
    pmf = [pdf(dm, Float64(b)) for b in 0:4]
    ref_disc = DiscreteNonParametric(collect(0:4), pmf ./ sum(pmf))
    for lp in (0.0, -0.1, -0.5, -1.5, -5.0, -Inf)
        @test invlogccdf(dm, lp) == float(invlogccdf(ref_disc, lp))
    end
    @test_throws DomainError invlogccdf(dm, 0.05)

    # Forwarding across Affine, Weighted, and Transformed.
    m = modify(LogNormal(1.0, 0.5), 0.3; link = log)
    am = affine(m; scale = 2.0, shift = 1.0)
    @test logccdf(am, invlogccdf(am, -100.0)) ≈ -100.0 atol = 1.0e-6
    @test invlogccdf(weight(m, 3.0), -50.0) ≈ invlogccdf(m, -50.0)
    # A thin is defective: the level must sit above the survival floor
    # log(1 - p), and inverts to the inner level.
    @test invlogccdf(thin(m, 0.4), -0.2) ≈
        invlogccdf(m, log((exp(-0.2) - 0.6) / 0.4))
    @test_throws DomainError invlogccdf(thin(m, 0.4), -50.0)
end

@testitem "Modified rand hazard inversion covers numeric and closed-form \
tails" begin
    using Distributions
    using Random
    using Statistics

    rng = MersenneTwister(123)
    d = modify(Gamma(2.0, 1.5), t -> 0.1 * t; link = log)
    xs = rand(rng, d, 2_000)
    for q in (1.0, 2.0, 3.0)
        @test isapprox(mean(xs .<= q), cdf(d, q); atol = 0.03)
    end
end

@testitem "Piecewise hazard: bounded bases, deep tails, primal and discrete \
rejection" begin
    using ModifiedDistributions, Distributions, ForwardDiff
    using EpiAwareADTools: primal

    # A zero-multiplier segment wholly past the support edge adds no hazard.
    @test !isnan(logccdf(gate(Weibull(1.5, 2.0), 1.0, 3.0), 1.0e300))
    @test occurrence_probability(gate(Uniform(0.0, 2.0), 1.0, 3.0)) ≈ 1.0
    d_bounded = modify(
        Uniform(0.0, 2.0),
        piecewise_effect(; breaks = [1.0], multipliers = [1.0, 0.0]);
        link = ModifiedDistributions.LogLink
    )
    @test !isnan(logccdf(d_bounded, 2.0))

    # Integer breaks, breakpoints at the support minimum and a Dual query.
    g = gate(Exponential(2.0), 1, 3)
    @test is_defective(g)
    d_min = modify(
        Exponential(2.0),
        piecewise_effect(; breaks = [0.0], multipliers = [1.0, 2.0]);
        link = ModifiedDistributions.LogLink
    )
    @test logccdf(d_min, 1.0) ≈ 2 * logccdf(Exponential(2.0), 1.0)

    # `primal` strips AD wrappers from a piecewise effect.
    eff = piecewise_effect(;
        breaks = ForwardDiff.Dual.([1.0, 3.0], 1.0),
        multipliers = ForwardDiff.Dual.([1.0, 2.0, 0.5], 1.0)
    )
    ep = primal(eff)
    @test eltype(ep.breaks) === Float64
    @test eltype(ep.multipliers) === Float64

    # A discrete base is rejected.
    @test_throws "a discrete base distribution requires" modify(
        Poisson(3.0),
        piecewise_effect(; breaks = [1.0], multipliers = [1.0, 2.0]);
        link = ModifiedDistributions.LogLink
    )
end

@testitem "Modified invlogccdf and rand for proper laws much wider than the \
base" begin
    using ModifiedDistributions
    using Distributions
    using Random

    # A strongly negative log-link effect and a negative additive effect each
    # give a proper law with a far heavier tail than the base.
    d_log = modify(Exponential(2.0), t -> -1.5; link = log)
    for lp in (-1.0, -10.0, -50.0)
        t = invlogccdf(d_log, lp)
        @test isfinite(t)
        @test logccdf(d_log, t) ≈ lp rtol = 1.0e-6
    end
    @test isfinite(quantile(d_log, 1 - 1.0e-6))
    @test !is_defective(d_log)

    d_id = modify(Exponential(2.0), -0.4; link = identity)
    for lp in (-1.0, -7.0, -20.0)
        t = invlogccdf(d_id, lp)
        @test isfinite(t)
        @test logccdf(d_id, t) ≈ lp rtol = 1.0e-6
    end
    xs = rand(MersenneTwister(1), d_id, 5_000)
    @test all(isfinite, xs)

    # However wide the law, every event happens: removing 99% of the hazard of
    # a unit Exponential leaves an Exponential with mean 100.
    d_wide = modify(Exponential(1.0), -0.99; link = identity)
    @test occurrence_probability(d_wide) ≈ 1.0 atol = 1.0e-8
    @test !is_defective(d_wide)
    ys = rand(MersenneTwister(2), d_wide, 20_000)
    @test ys isa Vector{Float64}
    @test mean(ys) ≈ 100.0 rtol = 0.03
end

@testitem "Piecewise hazard: exact invlogccdf, quantile and hazard-inversion \
rand" begin
    using ModifiedDistributions, Distributions, Random

    base = Weibull(1.5, 2.0)
    d = modify(
        base,
        piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.5]);
        link = ModifiedDistributions.LogLink
    )
    # invlogccdf inverts logccdf exactly, including deep in the tail.
    for lp in (-0.01, -0.5, -2.0, -10.0, -50.0)
        x = invlogccdf(d, lp)
        @test isfinite(x)
        @test logccdf(d, x) ≈ lp rtol = 1.0e-8
    end
    @test invlogccdf(d, 0.0) == minimum(d)
    @test quantile(d, 0.5) ≈ invlogccdf(d, log(0.5))
    @test cdf(d, quantile(d, 0.3)) ≈ 0.3

    # A gated (defective) law inverts inside the occurrence window only.
    g = gate(base, 1.0, 3.0)
    x = invlogccdf(g, log(0.9))
    @test 1.0 <= x <= 3.0
    @test logccdf(g, x) ≈ log(0.9)
    @test_throws DomainError invlogccdf(g, log(0.1))

    # rand uses hazard inversion: the proper law's draws are finite.
    xs = rand(MersenneTwister(1), d, 2_000)
    @test all(isfinite, xs)
end

@testitem "Sampling a defective law returns missing for non-occurrence" begin
    using ModifiedDistributions, Distributions, Random

    base = LogNormal(1.5, 0.5)
    for d in (
            modify(base, -0.4; link = identity),
            modify(base, t -> -0.4; link = identity),
        )
        p = occurrence_probability(d)
        @test p < 1
        xs = rand(MersenneTwister(1), d, 5_000)
        @test any(ismissing, xs)
        occurred = collect(skipmissing(xs))
        @test all(isfinite, occurred)
        @test length(occurred) / length(xs) ≈ p atol = 0.03
        @test rand(MersenneTwister(2), d) isa Union{Missing, Float64}
    end

    # A proper law never returns missing and keeps a plain Float64 batch.
    proper = modify(base, 0.4; link = identity)
    @test rand(MersenneTwister(3), proper, 100) isa Vector{Float64}
end

@testitem "Piecewise hazard: gate sampling returns missing for \
non-occurrence" begin
    using ModifiedDistributions, Distributions, Random

    g = gate(Weibull(1.5, 2.0), 1.0, 3.0)
    p = occurrence_probability(g)
    @test 0 < p < 1
    xs = rand(MersenneTwister(1), g, 5_000)
    @test any(ismissing, xs)
    occurred = collect(skipmissing(xs))
    @test all(x -> 1.0 <= x <= 3.0, occurred)
    @test length(occurred) / length(xs) ≈ p atol = 0.03
end

@testitem "Piecewise hazard: a small trailing multiplier is proper, and gate \
quantile at 1 throws" begin
    using ModifiedDistributions, Distributions, Random

    d = modify(
        Weibull(1.5, 2.0),
        piecewise_effect(; breaks = [1.0], multipliers = [1.0, 0.01]);
        link = ModifiedDistributions.LogLink
    )
    @test occurrence_probability(d) == 1.0
    @test !is_defective(d)
    @test !any(ismissing, rand(MersenneTwister(1), d, 1_000))

    g = gate(Weibull(1.5, 2.0), 1.0, 3.0)
    @test_throws DomainError quantile(g, 1.0)
    @test occurrence_probability(gate(Uniform(0.0, 2.0), 3.0, 4.0)) >= 0
end

@testitem "Defective law: occurred draws follow the conditional cdf" begin
    using ModifiedDistributions, Distributions, Random

    d = modify(LogNormal(1.5, 0.5), -0.4; link = identity)
    p = occurrence_probability(d)
    xs = collect(skipmissing(rand(MersenneTwister(7), d, 20_000)))
    for q in (3.0, 6.0, 12.0)
        @test mean(xs .<= q) ≈ cdf(d, q) / p atol = 0.02
    end
end

@testitem "The hazard-link argument takes functions and rejects anything \
else" begin
    using ModifiedDistributions, Distributions
    using LogExpFunctions: logit

    for l in (log, identity, logit)
        @test ModifiedDistributions._as_hazard_link(l) isa
            ModifiedDistributions.HazardLink
    end
    custom = ModifiedDistributions.hazard_link(log, exp)
    @test ModifiedDistributions._as_hazard_link(custom) === custom

    # Symbols and unknown functions are refused, with an error that names the
    # accepted links.
    for bad in (:log, :identity, :logit, :nope, sqrt)
        err = try
            ModifiedDistributions._as_hazard_link(bad)
        catch e
            e
        end
        @test err isa ArgumentError
        @test occursin("hazard_link", err.msg)
    end
    @test_throws ArgumentError modify(Exponential(1.0), 0.5; link = :nope)
end

@testitem "additive hazards: the density and its slope at a zero effect" begin
    using Distributions, ForwardDiff

    base = Gamma(2.0, 1.0)
    score(β) = logpdf(modify(base, β; link = identity), 3.0)
    @test score(0.0) ≈ logpdf(base, 3.0)
    # d/dβ of log(h + β) - βt, with h the base hazard.
    hazard = pdf(base, 3.0) / ccdf(base, 3.0)
    @test ForwardDiff.derivative(score, 0.0) ≈ 1 / hazard - 3.0
    @test ForwardDiff.derivative(score, 0.4) ≈ 1 / (hazard + 0.4) - 3.0
end

@testitem "proportional hazards: extreme quantiles and far-tail densities" begin
    using Distributions

    # An Exponential stays an Exponential with rate `exp(β)`.
    for (p, β) in ((1.0e-20, 0.0), (0.5, 40.0), (0.5, -40.0))
        @test quantile(modify(Exponential(1.0), β), p) ≈ -log1p(-p) / exp(β)
    end
    for base in (Normal(0.0, 1.0), Weibull(2.0, 1.0))
        @test logpdf(modify(base, -1.0), 1.0e200) == -Inf
    end
end

@testitem "a hazard modification of a thinned law keeps the thinning" begin
    using Distributions, Random

    # Thinning a unit Exponential by 0.5 gives the survival `1 - F / 2`.
    base = thin(Exponential(1.0), 0.5)
    laws = (
        "log link" => (modify(base, 1.0), 1 - 0.5^exp(1.0)),
        "no additive effect" => (modify(base, 0.0; link = identity), 0.5),
        "additive effect" => (modify(base, 0.2; link = identity), 1.0),
        "callable effect" => (modify(base, t -> 0.0; link = log), 0.5),
        "piecewise" => (
            modify(
                base,
                piecewise_effect(; breaks = [1.0], multipliers = [1.0, 2.0])
            ), 1 - 0.5^2 / (1 - (1 - exp(-1.0)) / 2),
        ),
    )
    for (name, (d, mass)) in laws
        @testset "$name" begin
            @test occurrence_probability(d) ≈ mass rtol = 1.0e-6
            @test cdf(d, 200.0) ≈ mass rtol = 1.0e-6
            xs = rand(Xoshiro(1), d, 4_000)
            @test count(!ismissing, xs) / 4_000 ≈ mass atol = 0.03
        end
    end

    # The clamp of a negative effect follows the thinned hazard, which falls
    # below 0.2 once `exp(-t) / (1 + exp(-t)) < 0.2`, at `t = log(4)`.
    clamped = modify(base, -0.2; link = identity)
    knot = log(4.0)
    @test cdf(clamped, 10.0) ≈ 1 - ccdf(base, knot) * exp(0.2 * knot) rtol =
        1.0e-6

    @test_throws "modify the law first and thin the result" modify(
        thin(DiscreteNonParametric([0, 1], [0.5, 0.5]), 0.5), zeros(2)
    )
end

@testitem "a discrete reporting hazard keeps its tail and small masses" begin
    using Distributions

    # The hazards worked out in high precision, where one bin's survival is the
    # product of the earlier non-reporting probabilities.
    n = 40
    exact = setprecision(BigFloat, 400) do
        p = [big(3.0)^k * exp(-big(3.0)) / factorial(big(k)) for k in 0:(n - 1)]
        left = reverse(cumsum(reverse(p)))
        hazards = exp(big(-2.0)) .* p ./ left
        hazards[end] = 1
        surv = cumprod([big(1.0); 1 .- hazards[1:(end - 1)]])
        Float64.(surv .* hazards)
    end
    d = modify(Poisson(3.0), fill(-2.0, n))
    @test pdf.(d, 0:(n - 1)) ≈ exact rtol = 1.0e-10
    @test all(isapprox.(pdf.(d, 0:(n - 1)), exact; rtol = 1.0e-8))

    # No effect on the logit scale returns the base, small masses included.
    masses = [1.0e-20, 1.0e-15, 0.5, 0.5 - 1.0e-15]
    base = DiscreteNonParametric([0, 1, 2, 3], masses)
    same = modify(base, zeros(4); link = ModifiedDistributions.LogitLink)
    @test all(isapprox.(pdf.(same, 0:3), masses; rtol = 1.0e-10))
end

@testitem "the quantile of a discrete modified law" begin
    using Distributions

    base = DiscreteNonParametric([0, 1, 4], [0.2, 0.3, 0.5])
    d = modify(base, zeros(3))
    for q in (0.0, 0.1, 0.2, 0.3, 0.9, 1.0)
        @test quantile(d, q) == quantile(base, q)
    end
    @test_throws DomainError quantile(d, 1.1)
end

@testitem "a discrete effect that gives an impossible hazard is refused" begin
    using Distributions, ForwardDiff

    # Twice the log effect takes the second bin's hazard above one.
    above = modify(Binomial(4, 0.5), [2.0, 2.0, 0.0, 0.0, 0.0])
    # An additive effect takes the first below zero.
    below = modify(
        Binomial(4, 0.5), [-0.2, 0.0, 0.0, 0.0, 0.0]; link = identity
    )
    for (d, bin) in ((above, 2), (below, 1))
        # A sampler can move away from here.
        @test all(==(-Inf), logpdf.(d, 0:4))
        for f in (pdf, cdf, ccdf, logcdf, logccdf)
            @test_throws "bin $bin gives a hazard" f(d, 1)
        end
        @test_throws "use the logit link" quantile(d, 0.5)
        @test_throws "use the logit link" mean(d)
    end
    score(e) = logpdf(
        modify(Binomial(4, 0.5), [e[1], 0.0, 0.0, 0.0, 0.0]), 1
    )
    @test iszero(ForwardDiff.gradient(score, [5.0]))
    # The helper for a plain vector says the same.
    apply = ModifiedDistributions._apply_hazard_link
    @test_throws "bin 1 gives a hazard" apply(
        [0.6, 0.4], [1.0, 0.0], ModifiedDistributions.LogLink
    )

    # A hazard of exactly one is possible, and so is one at the last point.
    whole = modify(Binomial(1, 0.5), [log(2.0), 0.0])
    @test pdf.(whole, 0:1) ≈ [1.0, 0.0] atol = 1.0e-15
    logit = modify(
        Binomial(4, 0.5), [2.0, 2.0, 0.0, 0.0, 0.0];
        link = ModifiedDistributions.LogitLink
    )
    @test sum(pdf.(logit, 0:4)) ≈ 1
    @test all(p -> 0 <= p <= 1, pdf.(logit, 0:4))
end

@testitem "a modified law at infinity" begin
    using Distributions

    g = Gamma(2.0, 1.0)
    curve(t) = 0.3 * exp(-t)
    effect = piecewise_effect(; breaks = [1.0], multipliers = [0.5, 2.0])
    laws = (
        modify(g, 0.3), modify(g, 0.2; link = identity),
        modify(g, -0.2; link = identity), modify(g, 0.0; link = identity),
        modify(LogNormal(1.5, 0.5), -0.4; link = identity),
        modify(LogNormal(1.5, 0.5), t -> -0.4; link = identity),
        modify(g, curve), modify(g, effect), gate(g, 0.0, 2.0),
    )
    for d in laws
        @test cdf(d, Inf) ≈ occurrence_probability(d)
        @test ccdf(d, Inf) ≈ 1 - occurrence_probability(d) atol = 1.0e-12
        @test pdf(d, Inf) == 0
    end
end

@testitem "a discrete modified law has mass on its points alone" begin
    using Distributions

    laws = (
        modify(Poisson(2.0), zeros(6)), modify(Poisson(2.0), fill(0.1, 6)),
        modify(
            DiscreteNonParametric([0.0, 0.5, 2.0], [0.2, 0.3, 0.5]), zeros(3)
        ),
        modify(affine(Poisson(2.0); scale = 0.1), zeros(6)),
    )
    for d in laws
        points = ModifiedDistributions._discrete_grid(d)
        @test sum(pdf.(d, points)) ≈ 1
        @test maximum(d) == last(points)
        @test minimum(d) == first(points)
        for x in points
            @test insupport(d, x)
            @test isfinite(logpdf(d, x))
        end
        for x in (points[2] + 0.03, last(points) + 0.03, last(points) + 1, -1.0)
            @test !insupport(d, x)
            @test pdf(d, x) == 0
            @test logpdf(d, x) == -Inf
        end
        # The cdf is a step, so it still has a value between two points.
        @test cdf(d, points[2] + 0.03) == cdf(d, points[2])
        @test cdf(d, maximum(d)) ≈ 1
        @test quantile(d, 1.0) == maximum(d)
    end
end

@testitem "a vector of points on a discrete law matches each point" begin
    using Distributions, ForwardDiff

    base = NegativeBinomial(5.0, 0.4)
    d = modify(base, fill(0.05, 12))
    xs = [3.0, 0.0, 2.5, 3.0, 11.0, 12.0, -1.0]
    for f in (pdf, logpdf, cdf, logcdf, ccdf, logccdf)
        @test f(d, xs) ≈ [f(d, x) for x in xs]
        @test f(weight(d, 1.0), xs) ≈ [f(d, x) for x in xs]
    end
    counts = [0, 2, 2, 5]
    @test loglikelihood(d, counts) ≈ sum(logpdf.(d, counts))
    score(e) = loglikelihood(modify(base, fill(e[1], 12)), counts)
    each(e) = sum(logpdf.(modify(base, fill(e[1], 12)), counts))
    @test ForwardDiff.gradient(score, [0.05]) ≈
        ForwardDiff.gradient(each, [0.05])
    # An impossible effect rules out every point, with a zero gradient.
    @test score([5.0]) == -Inf
    @test iszero(ForwardDiff.gradient(score, [5.0]))
end

@testitem "an added hazard draws the earlier of two times" begin
    using Distributions, Random

    g = Gamma(2.0, 1.0)
    # A thinned or gated base may never happen, and the added hazard still does.
    for base in (g, affine(g; shift = 1.0), thin(g, 0.5), gate(g, 0.5, 2.0))
        d = modify(base, 0.4; link = identity)
        draws = rand(Xoshiro(1), d, 20_000)
        @test draws isa Vector{Float64}
        for x in (1.5, 2.5, 4.0)
            @test count(<=(x), draws) / 20_000 ≈ cdf(d, x) atol = 0.015
        end
    end
    # With no added hazard the base can still never happen.
    never = modify(thin(g, 0.5), 0.0; link = identity)
    @test any(ismissing, rand(Xoshiro(1), never, 100))
end

@testitem "an effect that cannot be used says why" begin
    using Distributions, LogExpFunctions

    d = modify(Gamma(2.0, 0.2), 0.5; link = logit)
    @test isfinite(logpdf(d, 0.02))
    @test_throws "hazard between 0 and 1" logpdf(d, 3.0)
    @test_throws DomainError cdf(d, 3.0)
    @test_throws "one effect for each bin" modify(Poisson(2.0), Float64[])
end

@testitem "a vector of points on a piecewise law matches each point" begin
    using Distributions, ForwardDiff

    xs = [0.5, 3.0, 1.0, 7.5, 2.0, 0.0, -1.0, Inf]
    laws = (
        modify(
            Gamma(2.0, 1.0), piecewise_effect(;
                breaks = [1.0, 2.0, 4.0], multipliers = [0.5, 2.0, 0.0, 1.0]
            )
        ),
        gate(LogNormal(0.5, 0.4), 1.0, 3.0),
        # A break before the support starts.
        modify(
            affine(Gamma(2.0, 1.0); shift = 1.5), piecewise_effect(;
                breaks = [1.0, 2.0], multipliers = [0.5, 2.0, 1.0]
            )
        ),
    )
    for d in laws, f in (pdf, logpdf, cdf, logcdf, ccdf, logccdf)
        @test f(d, xs) ≈ [f(d, x) for x in xs]
    end
    @test isempty(logpdf(first(laws), Float64[]))

    function law(θ)
        return modify(
            Gamma(θ[1], 1.0), piecewise_effect(;
                breaks = [θ[2], 3.0], multipliers = θ[3:5]
            )
        )
    end
    data = [0.5, 1.5, 4.0]
    θ = [2.0, 1.0, 0.5, 2.0, 1.2]
    @test ForwardDiff.gradient(z -> loglikelihood(law(z), data), θ) ≈
        ForwardDiff.gradient(z -> sum(logpdf.(law(z), data)), θ)
end

@testitem "a law keeps its own copy of an array" begin
    using Distributions

    breaks, values = [1.0, 3.0], [0.5, 0.9, 0.2]
    g = Gamma(2.0, 1.0)
    laws = (
        modify(g, piecewise_effect(; breaks, multipliers = values)),
        thin(g, breaks, values),
        modify(Poisson(1.0), values; link = ModifiedDistributions.LogitLink),
    )
    before = [cdf(d, 2.0) for d in laws]
    breaks .= [0.1, 0.2]
    values .= 0.0
    @test [cdf(d, 2.0) for d in laws] == before
end

@testitem "the survival of a Gamma or Beta base inverts in both tails" begin
    using Distributions, ForwardDiff

    for base in (Gamma(2.0, 1.0), Gamma(0.05, 3.0), Beta(2.0, 3.0))
        d = modify(base, 0.3)
        for lp in (-1.0e-12, -0.5, -5.0, -25.0)
            @test logccdf(d, invlogccdf(d, lp)) ≈ lp rtol = 1.0e-6
        end
        @test invlogccdf(d, 0.0) == minimum(d)
        @test invlogccdf(d, -Inf) == maximum(d)
    end
    # The slope of the inverse is the inverse of the slope.
    d = modify(Gamma(2.0, 1.0), 0.3)
    slope = ForwardDiff.derivative(lp -> invlogccdf(d, lp), -60.0)
    x = invlogccdf(d, -60.0)
    @test slope ≈ -exp(logccdf(d, x) - logpdf(d, x))
end

@testitem "an added hazard stops at the end of the support" begin
    using Distributions, Random

    # A base that never happens four times in ten, and by 2.5 if it does.
    base = thin(truncated(Normal(1.0, 1.0), 0.0, 2.5), 0.6)
    mass = 1 - 0.4 * exp(-0.3 * 2.5)
    for effect in (0.3, t -> 0.3)
        d = modify(base, effect; link = identity)
        @test maximum(d) == 2.5
        @test occurrence_probability(d) ≈ mass
        @test cdf(d, 2.5) ≈ mass
        @test cdf(d, 10.0) ≈ mass
        @test logccdf(d, 10.0) ≈ log1p(-mass)
        draws = rand(Xoshiro(1), d, 5000)
        seen = collect(skipmissing(draws))
        @test maximum(seen) <= 2.5
        @test length(seen) / 5000 ≈ mass atol = 0.02
        @test mean(seen) ≈ mean(d) atol = 0.03
    end
end

@testitem "an added hazard where the density starts at zero" begin
    using Distributions, ForwardDiff

    # The density at 0 is the added hazard, whatever the base.
    for family in (Gamma, LogNormal, Weibull),
            effect in (e -> e, e -> (t -> e))

        score(θ) = logpdf(
            modify(family(θ[1], θ[2]), effect(θ[3]); link = identity), 0.0
        )
        @test score([2.0, 1.5, 0.3]) ≈ log(0.3)
        @test ForwardDiff.gradient(score, [2.0, 1.5, 0.3]) ≈ [0, 0, 1 / 0.3]
    end
end

@testitem "a matrix of hazard effects has a PMF for each reference date" begin
    using ModifiedDistributions: apply_hazard_effects
    using ForwardDiff

    # The first PMF has bins with no mass, the last has nothing left at the end.
    effects = [0.8 0.0 -1.5; 0.4 0.0 2.0; 0.0 0.0 0.3; -0.2 0.0 5.0]
    for pmf in (
            [0.0, 0.5, 0.0, 0.5], [0.2, 0.3, 0.3, 0.2], [0.5, 0.5, 0.0, 0.0],
        )
        together = apply_hazard_effects(pmf, effects)
        @test together ≈ stack(
            e -> apply_hazard_effects(pmf, e), eachcol(effects)
        )
        @test vec(sum(together; dims = 1)) ≈ ones(3)
    end
    # The baseline and the effects share one calculation.
    weights = [sin(i * j) for i in 1:4, j in 1:3]
    joint(x) = sum(
        weights .* apply_hazard_effects(x[1:4], reshape(x[5:16], 4, 3))
    )
    apart(x) = sum(
        sum(weights[:, j] .* apply_hazard_effects(x[1:4], x[(4j + 1):(4j + 4)]))
            for j in 1:3
    )
    x = [0.2; 0.3; 0.3; 0.2; vec(effects)]
    @test ForwardDiff.gradient(joint, x) ≈ ForwardDiff.gradient(apart, x)
    @test_throws DimensionMismatch apply_hazard_effects(ones(3) / 3, effects)
    @test size(apply_hazard_effects(ones(4) / 4, zeros(4, 0))) == (4, 0)
end

@testitem "breaks past the end of the support leave the gradient alone" begin
    using Distributions, ForwardDiff

    for base in (
            θ -> Uniform(0.0, θ[1]), θ -> Beta(θ[1], 1.5),
            θ -> truncated(Normal(θ[1], 1.0); lower = 0.0, upper = 8.0),
        )
        law(θ, breaks) = modify(
            base(θ), piecewise_effect(;
                breaks, multipliers = [θ[2]; fill(1.4, length(breaks))]
            )
        )
        score(θ, breaks) = logpdf(law(θ, breaks), 0.6) +
            quantile(law(θ, breaks), 0.3)
        θ = [2.0, 0.7]
        near, far = [0.4], [0.4, 9.0, 1.0e4]
        @test score(θ, far) ≈ score(θ, near)
        expected = ForwardDiff.gradient(θ -> score(θ, near), θ)
        @test ForwardDiff.gradient(θ -> score(θ, far), θ) ≈ expected
    end
end
