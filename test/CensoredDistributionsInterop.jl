# Interop between the modifiers and CensoredDistributions, in both directions:
# a modifier over a censored law, and a censored law over a modified one.

@testitem "Modifiers over censored laws: weight, thin and affine" begin
    using ModifiedDistributions, Distributions, CensoredDistributions, Random

    g = Gamma(2.0, 1.5)
    censored = (
        "primary_censored" => primary_censored(g, Uniform(0.0, 1.0)),
        "interval_censored" => interval_censored(g, 1.0),
    )
    for (name, c) in censored, x in (2.0, 3.0)
        # A likelihood weight scores the record and nothing else.
        w = weight(c, 2.0)
        @test cdf(w, x) == cdf(c, x)
        @test logccdf(w, x) == logccdf(c, x)
        @test logpdf(w, x) ≈ 2.0 * logpdf(c, x)
        @test minimum(w) == minimum(c)
        @test maximum(w) == maximum(c)
        @test quantile(w, 0.5) == quantile(c, 0.5)
        @test rand(MersenneTwister(1), w) == rand(MersenneTwister(1), c)

        # A thin makes the law defective: the cdf and density scale by p.
        t = thin(c, 0.5)
        @test cdf(t, x) ≈ 0.5 * cdf(c, x)
        @test logpdf(t, x) ≈ log(0.5) + logpdf(c, x)
        @test minimum(t) == minimum(c)
        @test maximum(t) == maximum(c)
        @test occurrence_probability(t) == 0.5
        draws = rand(MersenneTwister(1), t, 4_000)
        @test count(ismissing, draws) / length(draws) ≈ 0.5 atol = 0.03

        # An affine map moves the support, cdf, quantile and draws.
        a = affine(c; scale = 2.0, shift = 1.0)
        y = 2.0 * x + 1.0
        @test cdf(a, y) ≈ cdf(c, x)
        @test logccdf(a, y) ≈ logccdf(c, x)
        @test minimum(a) == 2.0 * minimum(c) + 1.0
        @test maximum(a) == 2.0 * maximum(c) + 1.0
        @test quantile(a, 0.5) ≈ 2.0 * quantile(c, 0.5) + 1.0
        @test rand(MersenneTwister(1), a) ≈ 2.0 * rand(MersenneTwister(1), c) + 1.0
    end
    # The continuous primary-censored density gets the log-Jacobian.
    pc = censored[1].second
    @test logpdf(affine(pc; scale = 2.0, shift = 1.0), 5.0) ≈ logpdf(pc, 2.0) - log(2.0)
end

@testitem "Hazard modification of a primary-censored law" begin
    using ModifiedDistributions, Distributions, CensoredDistributions, Random

    pc = primary_censored(Gamma(2.0, 1.5), Uniform(0.0, 1.0))

    # Proportional hazards: S* = S^exp(effect).
    m = modify(pc, 0.5; link = ModifiedDistributions.LogLink)
    for x in (1.0, 2.0, 4.0)
        @test logccdf(m, x) ≈ exp(0.5) * logccdf(pc, x)
        @test cdf(m, x) + ccdf(m, x) ≈ 1.0
    end
    @test occurrence_probability(m) == 1.0
    @test !is_defective(m)
    xs = rand(MersenneTwister(2), m, 20_000)
    for x in (1.5, 3.0)
        @test count(<=(x), xs) / length(xs) ≈ cdf(m, x) atol = 0.02
    end

    # Additive hazards keep the law proper and self-consistent.
    a = modify(pc, 0.2; link = ModifiedDistributions.IdentityLink)
    @test cdf(a, 2.0) + ccdf(a, 2.0) ≈ 1.0
    @test exp(logpdf(a, 2.0)) ≈ (cdf(a, 2.0 + 1.0e-5) - cdf(a, 2.0 - 1.0e-5)) / 2.0e-5 rtol = 1.0e-3

    # A gate leaves a defective law whose mass matches the base survival ratio.
    gp = gate(pc, 1.0, 5.0)
    p = 1 - exp(logccdf(pc, 5.0) - logccdf(pc, 1.0))
    @test occurrence_probability(gp) ≈ p
    @test is_defective(gp)
    @test cdf(gp, 50.0) ≈ p
end

@testitem "Censored laws over modified laws" begin
    using ModifiedDistributions, Distributions, CensoredDistributions, Random, QuadGK

    g = Gamma(2.0, 1.5)
    u = Uniform(0.0, 1.0)
    for (link, effect) in (
            (ModifiedDistributions.LogLink, 0.5), (ModifiedDistributions.IdentityLink, 0.2),
        )
        m = modify(g, effect; link)

        # Primary censoring convolves the modified delay with the primary event.
        p = primary_censored(m, u)
        for x in (2.0, 3.0, 5.0)
            F = quadgk(s -> cdf(m, x - s), 0.0, min(1.0, x))[1]
            f = quadgk(s -> pdf(m, x - s), 0.0, min(1.0, x))[1]
            @test cdf(p, x) ≈ F rtol = 1.0e-5
            @test pdf(p, x) ≈ f rtol = 1.0e-5
            @test logpdf(p, x) ≈ log(f) rtol = 1.0e-5
        end
        @test minimum(p) == minimum(m) + minimum(u)
        xs = rand(MersenneTwister(3), p, 20_000)
        @test count(<=(3.0), xs) / length(xs) ≈ cdf(p, 3.0) atol = 0.02

        # Interval censoring bins the modified law.
        q = interval_censored(m, 1.0)
        for k in (1.0, 2.0, 4.0)
            @test pdf(q, k) ≈ cdf(m, k + 1) - cdf(m, k) rtol = 1.0e-6
        end
        ks = rand(MersenneTwister(4), q, 20_000)
        @test count(==(2.0), ks) / length(ks) ≈ pdf(q, 2.0) atol = 0.02
    end

    # The weight, thin and affine layers inside a censored law act as they do
    # on the bare law.
    # (a thin scales the censored law by its probability).
    for (inner, ref, scale) in (
            (weight(g, 2.0), g, 1.0), (thin(g, 0.5), g, 0.5),
            (affine(g; scale = 2.0), Gamma(2.0, 3.0), 1.0),
        )
        p = primary_censored(inner, u)
        pref = primary_censored(ref, u)
        q = interval_censored(inner, 1.0)
        qref = interval_censored(ref, 1.0)
        for x in (2.0, 4.0)
            @test cdf(p, x) ≈ scale * cdf(pref, x) rtol = 1.0e-5
        end
        @test cdf(q, 3.0) ≈ scale * cdf(qref, 3.0)
        @test pdf(q, 3.0) ≈ scale * pdf(qref, 3.0)
    end
end

@testitem "Wrappers over a defective law keep its occurrence probability" begin
    using ModifiedDistributions, Distributions, Random

    gg = gate(Gamma(2.0, 1.5), 1.0, 5.0)
    p = occurrence_probability(gg)
    @test 0 < p < 1
    for (d, mass) in (
            weight(gg, 2.0) => p, thin(gg, 0.5) => 0.5 * p,
            affine(gg; scale = 2.0, shift = 1.0) => p,
            thin(affine(weight(gg, 2.0); scale = 2.0), 0.5) => 0.5 * p,
        )
        @test occurrence_probability(d) ≈ mass
        @test is_defective(d)
        @test cdf(d, maximum(d) - 1.0e-9) ≤ mass + 1.0e-9

        # A batch draw holds `missing` for the events that never occur.
        xs = rand(MersenneTwister(1), d, 20_000)
        @test eltype(xs) == Union{Missing, Float64}
        @test count(ismissing, xs) / length(xs) ≈ 1 - mass atol = 0.02
    end

    # A proper law keeps the standard batch path and type.
    proper = affine(Gamma(2.0, 1.5); scale = 2.0)
    @test !is_defective(proper)
    @test rand(MersenneTwister(1), proper, 3) isa Vector{Float64}
end

@testitem "Modified x CensoredDistributions: ForwardDiff gradients" begin
    using ModifiedDistributions, Distributions, CensoredDistributions
    using ForwardDiff

    u = Uniform(0.0, 1.0)
    cases = (
        "primary_censored(modify) logpdf" =>
            (θ -> logpdf(primary_censored(modify(Gamma(θ[1], 1.5), θ[2]), u), 3.0)),
        "primary_censored(modify) cdf" =>
            (θ -> cdf(primary_censored(modify(Gamma(θ[1], 1.5), θ[2]), u), 3.0)),
        "interval_censored(modify) logpdf" =>
            (θ -> logpdf(interval_censored(modify(Gamma(θ[1], 1.5), θ[2]), 1.0), 3.0)),
        "modify(primary_censored) logpdf" =>
            (θ -> logpdf(modify(primary_censored(Gamma(θ[1], 1.5), u), θ[2]), 3.0)),
        "modify(primary_censored) cdf" =>
            (θ -> cdf(modify(primary_censored(Gamma(θ[1], 1.5), u), θ[2]), 3.0)),
        "weight(primary_censored) logpdf" =>
            (θ -> logpdf(weight(primary_censored(Gamma(θ[1], 1.5), u), θ[2]), 3.0)),
        "affine(primary_censored) logpdf" =>
            (θ -> logpdf(affine(primary_censored(Gamma(θ[1], 1.5), u); scale = θ[2]), 3.0)),
    )
    θ0 = [2.0, 0.4]
    for (name, f) in cases
        grad = ForwardDiff.gradient(f, θ0)
        @test all(isfinite, grad)
        for i in eachindex(θ0)
            h = 1.0e-6
            e = zeros(2)
            e[i] = h
            fd = (f(θ0 .+ e) - f(θ0 .- e)) / (2h)
            @test grad[i] ≈ fd rtol = 1.0e-4 atol = 1.0e-6
        end
    end
end

@testitem "A likelihood weight stays outside censoring" begin
    using ModifiedDistributions, Distributions, CensoredDistributions
    using ModifiedDistributions: Weighted, get_dist, get_weight

    g = Gamma(2.0, 1.5)
    u = Uniform(0.0, 1.0)
    w = weight(g, 2.0)

    # Primary censoring: the weight scores the record, the law is the censored
    # base.
    p = primary_censored(w, u)
    pref = primary_censored(g, u)
    @test p isa Weighted
    @test get_weight(p) == 2.0
    @test get_dist(p) == pref
    @test logpdf(p, 3.0) ≈ 2.0 * logpdf(pref, 3.0)
    @test cdf(p, 3.0) == cdf(pref, 3.0)
    @test logpdf(primary_censored(w; primary_event = u), 3.0) ≈ logpdf(p, 3.0)

    # Interval censoring, regular and arbitrary intervals.
    q = interval_censored(w, 1.0)
    qref = interval_censored(g, 1.0)
    @test q isa Weighted
    @test logpdf(q, 2.0) ≈ 2.0 * logpdf(qref, 2.0)
    b = interval_censored(w, [0.0, 1.0, 2.5, 6.0])
    bref = interval_censored(g, [0.0, 1.0, 2.5, 6.0])
    @test b isa Weighted
    @test logpdf(b, 1.0) ≈ 2.0 * logpdf(bref, 1.0)

    # Double interval censoring.
    dd = double_interval_censored(w; primary_event = u, interval = 1.0)
    ddref = double_interval_censored(g; primary_event = u, interval = 1.0)
    @test dd isa Weighted
    @test logpdf(dd, 2.0) ≈ 2.0 * logpdf(ddref, 2.0)

    # A missing weight (an unweighted observation slot) is kept as missing.
    m = primary_censored(weight(g), u)
    @test m isa Weighted
    @test ismissing(get_weight(m))
end
