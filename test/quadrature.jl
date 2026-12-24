# Numeric integrals. The anchor is that a constant callable effect, or a general
# link that is numerically the log or identity link, reproduces the closed form.

@testitem "numeric hazard: constant callable ≡ log-link closed form" begin
    using Distributions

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

@testitem "numeric hazard: constant callable ≡ identity closed form" begin
    using Distributions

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

@testitem "numeric hazard: scalar general link (numeric branch)" begin
    using Distributions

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

@testitem "numeric hazard: clamped callable matches closed form far out" begin
    using Distributions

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

@testitem "numeric hazard: defective law quantile throws" begin
    using Distributions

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

@testitem "numeric hazard: quantile expands the bracket for a wide law" begin
    using Distributions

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

@testitem "numeric hazard: base with nonzero support minimum" begin
    using Distributions

    base = Uniform(1.0, 3.0)              # support minimum m = 1
    numeric = modify(base, _ -> 0.5; link = log)
    closed = modify(base, 0.5; link = log)
    for x in (1.5, 2.0, 2.5)
        @test logccdf(numeric, x) ≈ logccdf(closed, x) rtol = 1.0e-6
        @test logpdf(numeric, x) ≈ logpdf(closed, x) rtol = 1.0e-6
    end
end

@testitem "numeric hazard: time-varying effect is a proper law" begin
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

@testitem "numeric hazard: :logit on a continuous base errors above one" begin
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
    using Distributions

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

@testitem "moments of laws with no closed form" begin
    using Distributions

    # Laws that are a standard distribution in disguise.
    base = Exponential(2.0)
    for (d, same) in (
            (modify(base, 0.7; link = log), Exponential(2 / exp(0.7))),
            (modify(base, 0.3; link = identity), Exponential(1.25)),
            (modify(base, t -> 0.7; link = log), Exponential(2 / exp(0.7))),
            (tilt(Gamma(2.0, 1.0), -0.5), Gamma(2.0, 1 / 1.5)),
            (thin(Gamma(2.0, 1.0), t -> exp(-0.5 * t)), Gamma(2.0, 1 / 1.5)),
        )
        @test mean(d) ≈ mean(same) rtol = 1.0e-6
        @test var(d) ≈ var(same) rtol = 1.0e-6
        @test std(d) ≈ std(same) rtol = 1.0e-6
    end

    # A gate cuts the law off at both ends, given that the event happens.
    gated, cut = gate(base, 1.0, 3.0), truncated(base, 1, 3)
    @test mean(gated) ≈ mean(cut) rtol = 1.0e-6

    # A per-bin effect of zero leaves a discrete law unchanged.
    disc = DiscreteNonParametric([0, 1, 2], [0.2, 0.3, 0.5])
    @test mean(modify(disc, zeros(3))) ≈ mean(disc)
    @test var(modify(disc, zeros(3))) ≈ var(disc)

    @test_throws "infinite or too large" mean(modify(Pareto(0.9, 1.0), 0.0))
    @test_throws "estimate it from draws" mean(
        conditioned_on(Exponential(2.0), t -> t > 1.0)
    )
end

@testitem "numeric integrals do not depend on the units of time" begin
    using ModifiedDistributions, Distributions

    laws = (
        s -> tilt(LogNormal(log(s), 0.5), -80 / s),
        s -> tilt(LogNormal(log(s), 0.2), -50 / s),
        s -> tilt(LogNormal(log(s), 0.5), -2 / s),
        s -> tilt(Weibull(2.0, s), -3 / s),
        s -> thin(LogNormal(log(s), 0.5), t -> exp(-t / s)),
        s -> thin(Weibull(2.0, s), t -> 0.8 / (1 + t / s)),
        s -> modify(Gamma(2.0, s), t -> exp(-t / s)),
        s -> modify(Gamma(2.0, s), -0.1 / s; link = identity),
    )
    # Every value in units of `s`, at a point near the middle of each law.
    function summaries(law, s)
        d = law(s)
        x = quantile(law(1.0), 0.3) * s
        return [
            occurrence_probability(d), logpdf(d, x) + log(s), cdf(d, x),
            ccdf(d, x), quantile(d, 0.3) / s, mean(d) / s, var(d) / s^2,
        ]
    end
    for law in laws
        reference = summaries(law, 1.0)
        @test reference[3] + reference[4] ≈ 1 rtol = 1.0e-10
        for s in (1.0e-6, 1.0e-3, 100.0, 1.0e4, 1.0e6, 1.0e10)
            @test summaries(law, s) ≈ reference rtol = 1.0e-10
        end
    end
end

@testsnippet SeparatePeaks begin
    using Distributions, Random

    # Mixtures of narrow delays far apart, with weights down to 0.001 and times
    # from a millionth to a million.
    function separate_peaks(rng)
        n = rand(rng, 2:3)
        width = rand(rng, (0.005, 0.02, 0.2))
        medians = sort(exp.(rand(rng, n) .* log(3000)))
        medians .*= 10.0^rand(rng, -6:6)
        small = rand(rng, (0.001, 0.05, 0.3, 0.999))
        weights = n == 2 ? [small, 1 - small] :
            shuffle(rng, [small, 0.4 * (1 - small), 0.6 * (1 - small)])
        return LogNormal.(log.(medians), width), weights
    end

    # The integral of `exp(logg(t)) * pdf(t)` below `upper`: each component is
    # summed on its own fine grid in log time.
    function peak_sum(logg, parts, weights; upper = Inf)
        return sum(zip(parts, weights)) do (part, weight)
            mu, width = params(part)
            top = min(mu + 40 * width, log(upper))
            top > mu - 40 * width || return 0.0
            ys = range(mu - 40 * width, top; length = 20_001)
            values = map(ys) do y
                exp(logg(exp(y)) + logpdf(part, exp(y)) + y)
            end
            ends = (first(values) + last(values)) / 2
            weight * step(ys) * (sum(values) - ends)
        end
    end
end

@testitem "tilts and time thinning find every separate peak" setup = [
    SeparatePeaks,
] begin
    using ModifiedDistributions

    rng = Xoshiro(1)
    for _ in 1:60
        parts, weights = separate_peaks(rng)
        base = MixtureModel(parts, weights)
        first_peak, last_peak = median(parts[1]), median(parts[end])
        between = 1.01 * sqrt(first_peak * last_peak)

        rate = -rand(rng, (0.001, 0.05, 1.0, 20.0)) / first_peak
        p(t) = 0.1 + 0.8 * exp(-0.1 * t / first_peak)
        # A tilt is summed relative to its value at the first peak.
        for (d, logg) in (
                (tilt(base, rate), t -> rate * (t - first_peak)),
                (thin(base, p), t -> log(p(t))),
            )
            total(f; kwargs...) = peak_sum(
                t -> logg(t) + f(t), parts, weights; kwargs...
            )
            mass = total(t -> 0.0)
            happens = occurrence_probability(d)
            # The log normaliser of a tilt, or the mass of a thinned law.
            @test logpdf(d, first_peak) ≈ logpdf(base, first_peak) +
                logg(first_peak) - log(mass / happens) atol = 1.0e-9
            centre = total(log) / mass
            @test mean(d) ≈ centre rtol = 1.0e-8
            spread = total(t -> 2 * log(abs(t - centre))) / mass
            @test var(d) ≈ spread rtol = 1.0e-7
            below = happens * total(t -> 0.0; upper = between) / mass
            @test cdf(d, between) ≈ below atol = 1.0e-6
            @test cdf(d, between) + ccdf(d, between) ≈ 1 rtol = 1.0e-9
        end
    end
end

@testitem "hazard changes find every separate peak" setup = [
    SeparatePeaks,
] begin
    using ModifiedDistributions

    rng = Xoshiro(2)
    for _ in 1:60
        parts, weights = separate_peaks(rng)
        base = MixtureModel(parts, weights)
        first_peak, last_peak = median(parts[1]), median(parts[end])
        for x in (first_peak, sqrt(first_peak * last_peak), last_peak)
            # An effect of zero, and an added hazard with a known integral.
            same = modify(base, t -> 0.0)
            @test logccdf(same, x) ≈ logccdf(base, x) rtol = 1.0e-8
            extra(t) = 0.2 / first_peak * exp(-t / first_peak)
            added = modify(base, extra; link = identity)
            @test logccdf(added, x) ≈
                logccdf(base, x) + 0.2 * expm1(-x / first_peak) rtol = 1.0e-8
            # The closed form for a constant negative effect against the
            # numeric route.
            cut = -0.05 / first_peak
            closed = modify(base, cut; link = identity)
            numeric = modify(base, t -> cut; link = identity)
            @test logccdf(closed, x) ≈ logccdf(numeric, x) atol = 1.0e-8
        end
    end
end

@testitem "an infinite moment is an error" begin
    using ModifiedDistributions, Distributions

    d = thin(Pareto(2.2, 1.0), t -> 0.5)
    @test mean(d) ≈ mean(Pareto(2.2, 1.0))
    @test var(d) ≈ var(Pareto(2.2, 1.0))
    @test_throws "infinite" var(thin(Pareto(2.0, 1.0), t -> 0.5))
    @test_throws "infinite" mean(thin(Pareto(1.0, 1.0), t -> 0.5))
end

@testitem "a mixture of many narrow peaks keeps all of its mass" begin
    using Distributions

    # The largest peak hides the smaller ones from a rule that settles early.
    peaks = LogNormal.(
        log.([1.4, 3.3, 14.0, 53.0, 1090.0, 5400.0, 5490.0]), 1.0e-3
    )
    weights = [0.04, 0.005, 4.0e-6, 0.35, 0.05, 0.37, 0.184996]
    d = thin(MixtureModel(peaks, weights), t -> 0.5)
    @test occurrence_probability(d) ≈ 0.5 rtol = 1.0e-8
    @test mean(d) ≈ sum(weights .* mean.(peaks)) rtol = 1.0e-8
end

@testitem "a base with an approximate cdf does not split forever" begin
    using ConvolvedDistributions, Distributions

    # The density and the cdf of this sum differ by about 1%.
    base = convolved(Gamma(0.5, 3.0), Weibull(1.5, 3.0))
    @test occurrence_probability(thin(base, t -> 0.5)) ≈ 0.5 rtol = 0.03
    d = tilt(base, -0.2)
    @test cdf(d, 5.0) + ccdf(d, 5.0) ≈ 1 rtol = 0.03
end

@testitem "a tilt of a numeric law matches the direct tilt" begin
    using Distributions

    for base in (
            LogNormal(1.5, 0.5),
            MixtureModel(LogNormal.(log.([5.0, 600.0]), 0.1), [0.5, 0.5]),
        )
        direct = tilt(base, -0.01)
        nested = tilt(thin(base, t -> 1.0), -0.01)
        @test logpdf(nested, 5.0) ≈ logpdf(direct, 5.0) rtol = 1.0e-9
        @test mean(nested) ≈ mean(direct) rtol = 1.0e-9
    end
end

@testitem "a quantile between two separate peaks stays between them" begin
    using Distributions

    base = MixtureModel(LogNormal.(log.([5.0, 600.0]), 0.1), [0.5, 0.5])
    d = thin(base, t -> 1.0)
    for p in (0.5 - 1.0e-13, 0.5, 0.5 + 1.0e-13)
        @test 8 < quantile(d, p) < 400
        @test cdf(d, quantile(d, p)) ≈ p rtol = 1.0e-9
        @test 8 < invlogccdf(d, log1p(-p)) < 400
    end
end

@testitem "a clamped hazard finds a dip between the nodes of a rule" begin
    using Distributions

    # The hazard dips below the clamp for about 1% of the way to `x`.
    medians = [74.337175, 263.597288, 524.710289]
    weights = [0.280093817, 0.433322805, 0.286583378]
    base = MixtureModel(LogNormal.(log.(medians), 0.05), weights)
    effect, x = -0.0272821824, 574.506022
    ts = exp.(range(log(50.0), log(x); length = 200_001))
    rates = max.(pdf.(base, ts) ./ ccdf.(base, ts) .+ effect, 0.0)
    H = sum((rates[1:(end - 1)] .+ rates[2:end]) .* diff(ts)) / 2
    @test logccdf(modify(base, effect; link = identity), x) ≈ -H rtol = 1.0e-6
    @test logccdf(modify(base, t -> effect; link = identity), x) ≈ -H rtol =
        1.0e-6
end

@testitem "the mean of a clamped hazard differentiates in a Gamma shape" begin
    using Distributions, ForwardDiff

    f(θ) = mean(
        modify(Gamma(θ[1], θ[2]), t -> -θ[3] * exp(-t); link = identity)
    )
    θ = [2.0, 1.5, 0.1]
    steps = [1.0e-5 .* (1:3 .== i) for i in 1:3]
    reference = [(f(θ .+ h) - f(θ .- h)) / 2.0e-5 for h in steps]
    @test ForwardDiff.gradient(f, θ) ≈ reference rtol = 1.0e-4
end

@testitem "thinning keeps the mass next to an infinite density" begin
    using Distributions

    # The mass and the first moment of a linear probability are known.
    p(t) = 0.5 + 0.4 * t
    for a in (2.0, 0.2, 0.05), b in (0.5, 0.2, 0.05)
        base = Beta(a, b)
        d = thin(base, p)
        mass = 0.5 + 0.4 * mean(base)
        @test occurrence_probability(d) ≈ mass rtol = 1.0e-9
        second = var(base) + mean(base)^2
        @test mean(d) ≈ (0.5 * mean(base) + 0.4 * second) / mass rtol = 1.0e-9
    end
end

@testitem "a function effect on a law with no lower end" begin
    using Distributions, ForwardDiff

    # A constant function is the closed form, far into the lower tail too.
    families = (Normal, Gumbel, Logistic, (m, s) -> m + s * TDist(3.0))
    for family in families, x in (-20.0, -6.0, 1.0, 4.0)
        base = family(1.0, 1.0)
        varying, constant = modify(base, t -> 0.1), modify(base, 0.1)
        for f in (logpdf, logccdf)
            @test f(varying, x) ≈ f(constant, x) rtol = 1.0e-8
        end
        @test cdf(varying, x) ≈ cdf(constant, x) rtol = 1.0e-6
        score(θ, effect) = logpdf(modify(family(θ[1], θ[2]), effect(θ[3])), x)
        θ = [1.0, 1.0, 0.1]
        @test ForwardDiff.gradient(θ -> score(θ, e -> (t -> e)), θ) ≈
            ForwardDiff.gradient(θ -> score(θ, identity), θ) rtol = 1.0e-6
    end
    d = modify(Normal(1.0, 1.0), t -> 0.1)
    @test quantile(d, 0.3) ≈ quantile(modify(Normal(1.0, 1.0), 0.1), 0.3)
    # An added hazard would have no start.
    for effect in (0.1, t -> 0.1)
        @test_throws "finite lower support bound" modify(
            Normal(1.0, 1.0), effect; link = identity
        )
    end
end

@testitem "a hazard that fades far past the bulk of its base" begin
    using Distributions

    # The hazard of each base falls below the effect where almost none of the
    # base is left, and more of the slower law is.
    for (base, effect) in (
            (LogNormal(1.0, 0.3), -1.0), (LogNormal(1.0, 0.3), -0.7),
            (LogNormal(1.0, 0.3), -0.2), (InverseGamma(6.0, 5.0), -0.1),
        )
        ts = exp.(range(-6, 8; length = 200_001))
        rates = max.(exp.(logpdf.(base, ts) .- logccdf.(base, ts)) .+ effect, 0)
        steps = (rates[1:(end - 1)] .+ rates[2:end]) .* diff(ts) ./ 2
        total = sum(steps)
        for d in (
                modify(base, effect; link = identity),
                modify(base, t -> effect; link = identity),
            )
            @test occurrence_probability(d) ≈ -expm1(-total) rtol = 1.0e-7
            for i in (120_001, 140_001, 200_001)
                @test logccdf(d, ts[i]) ≈ -sum(steps[1:(i - 1)]) rtol = 1.0e-5
            end
            @test logpdf(d, last(ts)) == logpdf(d, Inf) == -Inf
        end
    end
end

@testitem "every event happens under a function effect with no lower end" begin
    using Distributions, Random

    d = modify(Normal(1.0, 1.0), t -> 0.1)
    @test occurrence_probability(d) ≈ 1
    @test cdf(d, Inf) ≈ 1
    @test rand(Xoshiro(1), d, 100) isa Vector{Float64}
end

@testitem "the density at the end of a bounded support" begin
    using Distributions

    # Nothing is left there and the hazard is infinite, but the density under an
    # added hazard is finite. It is the limit from inside.
    for base in (Uniform(0.0, 2.0), truncated(LogNormal(1.0, 0.5); upper = 4.0))
        x = maximum(base)
        for effect in (0.2, -0.2, t -> 0.2 * exp(-t), t -> -0.2)
            d = modify(base, effect; link = identity)
            @test logpdf(d, x) ≈ logpdf(d, x - 1.0e-6) rtol = 1.0e-4
            @test logpdf(d, [x]) ≈ [logpdf(d, x)]
        end
        # A scaled hazard takes the density to zero or to infinity.
        for effect in (0.3, t -> 0.3)
            @test logpdf(modify(base, effect), x) == -Inf
        end
        for effect in (-0.3, t -> -0.3)
            @test logpdf(modify(base, effect), x) == Inf
        end
        for effect in (0.0, t -> 0.0)
            @test logpdf(modify(base, effect), x) ≈ logpdf(base, x) rtol =
                1.0e-4
        end
    end
    # No density at the end stays none.
    @test logpdf(modify(Beta(2.0, 2.0), -0.2; link = identity), 1.0) == -Inf
end
