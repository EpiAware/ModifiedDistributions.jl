@testitem "SurvivalDistributions extension: loads with SurvivalDistributions" begin
    using SurvivalDistributions
    @test Base.get_extension(
        ModifiedDistributions,
        :ModifiedDistributionsSurvivalDistributionsExt,
    ) !== nothing
end

@testitem "SurvivalDistributions extension: hazard, loghazard, and cumhazard on Modified" begin
    using Distributions
    using ForwardDiff
    using QuadGK
    using SurvivalDistributions

    base = Weibull(2.0, 3.0)
    for (link, beta) in ((log, 0.5), (log, -0.4), (identity, 0.3), (identity, -0.1))
        d = modify(base, beta; link = link)
        for t in (0.5, 1.5, 3.0)
            @test cumhazard(d, t) ≈ -logccdf(d, t) rtol = 1.0e-12
            @test hazard(d, t) ≈ pdf(d, t) / ccdf(d, t) rtol = 1.0e-10
            @test loghazard(d, t) ≈ log(hazard(d, t)) rtol = 1.0e-10
            @test censored_loglikelihood(d, t, true) ≈ logpdf(d, t) rtol = 1.0e-10
            @test censored_loglikelihood(d, t, false) ≈ logccdf(d, t) rtol = 1.0e-10
        end
    end

    # Deep tail where ccdf underflows to 0.0: cumhazard and loghazard stay finite.
    dexp = modify(Exponential(2.0), 0.3; link = log)
    t_tail = 5_000.0
    @test ccdf(dexp, t_tail) == 0.0
    @test isfinite(cumhazard(dexp, t_tail))
    @test cumhazard(dexp, t_tail) ≈ exp(0.3) * (t_tail / 2.0) rtol = 1.0e-12
    @test hazard(dexp, t_tail) ≈ exp(0.3) / 2.0 rtol = 1.0e-12
    @test loghazard(dexp, t_tail) ≈ 0.3 - log(2.0) rtol = 1.0e-12

    # Clamped negative additive effect: zero hazard -> -Inf loghazard.
    dclamp = modify(LogNormal(1.5, 0.5), -0.4; link = identity)
    @test hazard(dclamp, 0.05) == 0.0
    @test loghazard(dclamp, 0.05) == -Inf
    @test cumhazard(dclamp, 5.0) ≈ -logccdf(dclamp, 5.0) rtol = 1.0e-12

    # Numeric path (callable effect): hazard & loghazard evaluate cleanly at t,
    # and cumhazard integrates via QuadGK.
    dnum = modify(Gamma(2.0, 1.5), t -> 0.2 * t; link = log)
    t0 = 2.0
    @test hazard(dnum, t0) ≈ pdf(dnum, t0) / ccdf(dnum, t0) rtol = 1.0e-6
    @test loghazard(dnum, t0) ≈ log(hazard(dnum, t0)) rtol = 1.0e-6
    @test cumhazard(dnum, t0) ≈ -logccdf(dnum, t0) rtol = 1.0e-12

    # Outside support returns 0 hazard / -Inf loghazard.
    @test hazard(dexp, -1.0) == 0.0
    @test loghazard(dexp, -1.0) == -Inf
    @test cumhazard(dexp, -1.0) == 0.0

    # Affine, Weighted, and Transformed forwarding (continuous includes 1 / scale
    # Jacobian; discrete does not).
    a = affine(dexp; scale = 2.0, shift = 1.0)
    @test hazard(a, 5.0) ≈ hazard(dexp, 2.0) / 2.0 rtol = 1.0e-12
    @test loghazard(a, 5.0) ≈ loghazard(dexp, 2.0) - log(2.0) rtol = 1.0e-12
    @test cumhazard(a, 5.0) ≈ cumhazard(dexp, 2.0) rtol = 1.0e-12

    adisc = affine(Poisson(3.0); scale = 2.0, shift = 1.0)
    @test hazard(adisc, 5.0) ≈ pdf(adisc, 5.0) / ccdf(adisc, 5.0) rtol = 1.0e-12
    @test loghazard(adisc, 5.0) ≈ log(hazard(adisc, 5.0)) rtol = 1.0e-12
    @test cumhazard(adisc, 5.0) ≈ -logccdf(adisc, 5.0) rtol = 1.0e-12

    w = weight(dexp, 3.0)
    @test hazard(w, 2.0) == hazard(dexp, 2.0)
    @test loghazard(w, 2.0) == loghazard(dexp, 2.0)
    @test cumhazard(w, 2.0) == cumhazard(dexp, 2.0)

    tr = thin(dexp, 0.4)
    @test hazard(tr, 2.0) == hazard(dexp, 2.0)
    @test loghazard(tr, 2.0) == loghazard(dexp, 2.0)
    @test cumhazard(tr, 2.0) == cumhazard(dexp, 2.0)

    # ForwardDiff through hazard, loghazard, and cumhazard wrt β.
    dh = ForwardDiff.derivative(β -> hazard(modify(Exponential(2.0), β; link = log), 1.5), 0.3)
    dlh = ForwardDiff.derivative(β -> loghazard(modify(Exponential(2.0), β; link = log), 1.5), 0.3)
    dch = ForwardDiff.derivative(β -> cumhazard(modify(Exponential(2.0), β; link = log), 1.5), 0.3)
    @test dh ≈ exp(0.3) / 2.0 rtol = 1.0e-12
    @test dlh ≈ 1.0 rtol = 1.0e-12
    @test dch ≈ exp(0.3) * 0.75 rtol = 1.0e-12
end

@testitem "SurvivalDistributions: piecewise hazard, loghazard and cumhazard" begin
    using ModifiedDistributions, Distributions, SurvivalDistributions

    base = Weibull(1.5, 2.0)
    d = modify(
        base,
        piecewise_effect(; breaks = [1.0, 3.0], multipliers = [1.0, 2.0, 0.0]);
        link = ModifiedDistributions.LogLink
    )
    for t in (0.5, 1.5, 2.9, 4.0)
        m = (1.0, 2.0, 0.0)[t < 1.0 ? 1 : (t < 3.0 ? 2 : 3)]
        @test hazard(d, t) ≈ m * hazard(base, t)
        @test cumhazard(d, t) ≈ -logccdf(d, t)
    end
    # Inside a positive-multiplier segment the hazard matches pdf / ccdf.
    @test hazard(d, 1.5) ≈ pdf(d, 1.5) / ccdf(d, 1.5)
    @test loghazard(d, 1.5) ≈ log(hazard(d, 1.5))
    # A zero multiplier has zero hazard and a -Inf log-hazard.
    @test hazard(d, 4.0) == 0
    @test loghazard(d, 4.0) == -Inf
end
