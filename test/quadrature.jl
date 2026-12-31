@testitem "a numeric hazard change agrees with the closed form" begin
    using Distributions
    using ModifiedDistributions: LogLink, hazard_link

    # The log link written with other functions, so it has no closed form.
    other_log = hazard_link(h -> log(h), z -> exp(z))
    @test typeof(other_log) !== typeof(LogLink)
    for (base, β, link, effect, numeric_link) in (
            (Gamma(2.0, 1.5), 0.4, log, t -> 0.4, log),
            (Gamma(2.0, 1.5), 0.3, identity, t -> 0.3, identity),
            (Gamma(2.0, 1.5), -0.2, identity, t -> -0.2, identity),
            (LogNormal(0.6, 0.5), -0.3, log, -0.3, other_log),
            # The support does not start at zero.
            (Uniform(1.0, 3.0), 0.5, log, t -> 0.5, log),
        )
        closed = modify(base, β; link)
        numeric = modify(base, effect; link = numeric_link)
        for x in quantile.(base, (0.1, 0.4, 0.7, 0.95))
            for f in (logpdf, logccdf, cdf, ccdf)
                @test f(numeric, x) ≈ f(closed, x) rtol = 1.0e-5
            end
        end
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

@testitem "the quantile of a numeric defective law" begin
    using Distributions

    base = LogNormal(1.5, 0.5)
    d = modify(base, _ -> -0.4; link = identity)
    total = cdf(d, 1.0e4)
    @test total < 1
    for p in (0.5 * total, 0.9 * total)
        @test cdf(d, quantile(d, p)) ≈ p rtol = 1.0e-3
    end
    # Events come later than in the base, so the search looks further.
    @test quantile(d, 0.9 * total) > quantile(base, 0.9 * total)
    # Past the total mass there is no quantile.
    @test_throws "is undefined" quantile(d, min(total + 0.3, 0.999))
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
    @test_throws "hazard between 0 and 1" logccdf(d, 5.0)
    @test_throws "hazard between 0 and 1" logpdf(d, 5.0)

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

@testitem "a batch on one mesh scores each point as on its own" begin
    using Distributions, ForwardDiff

    bases = (
        Gamma(2.0, 1.5), Weibull(0.7, 2.0), Uniform(1.0, 3.0), Normal(1.0, 1.0),
        censored(Normal(1.0, 1.0); lower = 0.0, upper = 2.5),
        MixtureModel(LogNormal.(log.([1.0, 300.0]), 0.02), [0.5, 0.5]),
    )
    effects = (
        (log, t -> 0.2 * exp(-t)), (identity, t -> -0.2 * exp(-t)),
        (identity, -0.2), (identity, 0.2),
    )
    for base in bases, (link, effect) in effects
        link === identity && minimum(base) == -Inf && continue
        d = modify(base, effect; link)
        @test ModifiedDistributions.has_batched_method(logpdf, d) ==
            (effect !== 0.2)
        # Out of order, repeated, outside the support, at its ends and far out.
        xs = [
            quantile.(base, [0.6, 0.1, 0.95, 0.1]); -1.0; 0.0; 2.5; 3.0; 400.0;
            Inf
        ]
        for f in (logpdf, pdf, logccdf, ccdf, cdf, logcdf)
            @test f(d, xs) ≈ [f(d, x) for x in xs] rtol = 1.0e-7
            @test f(d, xs) isa Vector{Float64}
        end
        @test loglikelihood(d, xs[1:4]) ≈ sum(logpdf(d, x) for x in xs[1:4])
        @test isempty(logpdf(d, Float64[]))
        @test logpdf(d, xs[1:1]) == [logpdf(d, xs[1])]
        # The points can be fitted too.
        ys = xs[1:4]
        @test ForwardDiff.gradient(y -> loglikelihood(d, y), ys) ≈
            [ForwardDiff.derivative(y -> logpdf(d, y), y) for y in ys]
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
        same = piecewise_effect(; breaks = [1.0], multipliers = [2.0, 1.0])
        for effect in (0.0, t -> 0.0, same)
            d = modify(base, effect)
            @test logpdf(d, x) ≈ logpdf(d, x - 1.0e-6) rtol = 1.0e-4
        end
        for (last_step, expected) in ((0.5, Inf), (2.0, -Inf), (0.0, -Inf))
            steps = piecewise_effect(;
                breaks = [1.0], multipliers = [1.0, last_step]
            )
            @test logpdf(modify(base, steps), x) == expected
        end
    end
    # The survival at the end of some of these rounds to more than zero.
    for shift in -20:20
        base = truncated(LogNormal(1 + 1.0e-5 * shift, 0.5); upper = 4.0)
        for effect in (-0.2, t -> 0.2)
            d = modify(base, effect; link = identity)
            @test logpdf(d, 4.0) ≈ logpdf(d, 4.0 - 1.0e-6) rtol = 1.0e-4
        end
    end
    # No density at the end stays none.
    @test logpdf(modify(Beta(2.0, 2.0), -0.2; link = identity), 1.0) == -Inf
end

@testitem "integrals over a stepped law follow the steps and their breaks" begin
    using Distributions, ForwardDiff
    using ModifiedDistributions: LogLink

    stepped(base, x) = modify(
        base, piecewise_effect(; breaks = x[1:2], multipliers = x[3:5]);
        link = LogLink
    )
    # Over an `Exponential(1)` the multipliers are the hazard, so the survival
    # and its integrals are sums of exponentials.
    function exact(x)
        starts, rates, H = [0; x[1:2]], x[3:5], 0
        first_moment, second_moment = 0, 0
        for i in 1:3
            a, r = starts[i], rates[i]
            tail(t) = exp(-r * (t - a)) .* (1 / r, 2 * (t / r + 1 / r^2))
            part = tail(a) .- (i == 3 ? (0, 0) : tail(starts[i + 1]))
            first_moment += exp(-H) * part[1]
            second_moment += exp(-H) * part[2]
            i == 3 || (H += r * (starts[i + 1] - a))
        end
        return [first_moment, second_moment - first_moment^2]
    end
    moments(x) = [f(stepped(Exponential(1.0), x)) for f in (mean, var)]
    all_multipliers = (
        [1.0, 1.0, 1.0], [0.5, 0.5, 0.5], [0.5, 0.5 + 1.0e-7, 0.5],
        [0.5, 0.8, 0.3],
    )
    for multipliers in all_multipliers
        x = [1.0; 2.0; multipliers]
        @test moments(x) ≈ exact(x) rtol = 1.0e-10
        @test ForwardDiff.jacobian(moments, x) ≈
            ForwardDiff.jacobian(exact, x) atol = 1.0e-6
    end

    # The same law inside other integrals.
    shared(x) = mean(
        thin(stepped(Gamma(2.0, 1.0), x), x[1:2], [0.3, 0.5, 0.9])
    )
    over = Any[
        d -> mean(tilt(d, -0.2)), d -> cdf(tilt(d, -0.2), 1.7),
        d -> mean(tilt(truncated(d; upper = 4.0), 0.1)),
        d -> occurrence_probability(thin(d, t -> exp(-t))),
        d -> mean(modify(d, -0.01; link = identity)),
        d -> logccdf(modify(d, t -> 0.1 * t; link = identity), 2.7),
        d -> sum(
            logccdf(modify(d, t -> 0.1 * t; link = identity), [0.5, 1.5, 2.7])
        ),
    ]
    scores = [[x -> f(stepped(Gamma(2.0, 1.0), x)) for f in over]; shared]
    for multipliers in all_multipliers, f in scores
        x = [1.0; 2.0; multipliers]
        steps = map(eachindex(x)) do i
            e = [j == i ? 1.0e-4 : 0.0 for j in eachindex(x)]
            (f(x + e) - f(x - e)) / 2.0e-4
        end
        @test ForwardDiff.gradient(f, x) ≈ steps atol = 1.0e-5
    end
end

@testitem "moments of a gate follow the time that it closes" begin
    using Distributions, ForwardDiff

    # Over an `Exponential(1)` the events that happen are those of the same law
    # on the window. Nothing has a density after it closes.
    gated(x) = gate(Exponential(1.0), x[1], x[2])
    stepped(x) = modify(
        Exponential(1.0),
        piecewise_effect(; breaks = x, multipliers = [0.0, 1.0, 0.0]),
    )
    function exact(x)
        w = x[2] - x[1]
        return [
            x[1] + 1 - w / expm1(w), 1 - w^2 * exp(w) / expm1(w)^2,
        ]
    end
    second(f, x) = ForwardDiff.jacobian(y -> ForwardDiff.jacobian(f, y), x)
    x = [1.0, 2.5]
    for law in (gated, stepped)
        moments(x) = [f(law(x)) for f in (mean, var)]
        @test moments(x) ≈ exact(x)
        @test ForwardDiff.jacobian(moments, x) ≈ ForwardDiff.jacobian(exact, x)
        @test second(moments, x) ≈ second(exact, x) rtol = 1.0e-5
    end

    # The same law thinned by a function: the integral of `exp(-t)` times the
    # density, which is `exp(-(t - x[1]))` on the window.
    detected(x) =
        occurrence_probability(thin(gated(x), t -> exp(-t)))
    exact_mass(x) = exp(-x[1]) * -expm1(-2 * (x[2] - x[1])) / 2
    @test detected(x) ≈ exact_mass(x)
    @test ForwardDiff.gradient(detected, x) ≈
        ForwardDiff.gradient(exact_mass, x)
end

@testitem "integrals follow an end of the support that moves" begin
    using Distributions, ForwardDiff

    # The shapes are close to 1, so the density goes to zero steeply at the end.
    base = Weibull(1.05, 2.0)
    effect(t) = 0.1 * sin(t)
    cut(θ) = truncated(Weibull(1.5, 2.0); upper = 2θ)
    shifted(θ) = affine(base; shift = θ)
    stepped = modify(
        base, piecewise_effect(; breaks = [0.02], multipliers = [0.5, 2.0])
    )
    detected(d) = occurrence_probability(thin(d, t -> exp(-t)))
    xs = [1.6, 2.0, 2.95, 5.0]
    targets = (
        θ -> mean(modify(cut(θ), 0.02)), θ -> var(modify(cut(θ), 0.1)),
        θ -> var(modify(Uniform(1.0, 2θ), 0.05)),
        θ -> detected(affine(Beta(2.0, 1.1); scale = 2θ)),
        θ -> detected(shifted(θ)), θ -> cdf(tilt(shifted(θ), -0.3), 3.0),
        θ -> cdf(modify(shifted(θ), effect), 3.0),
        θ -> sum(cdf(modify(shifted(θ), effect), xs)),
        θ -> sum(cdf(modify(thin(cut(θ), 0.6), effect), [2.0, 2.99, 4.0])),
        # A hazard that is taken down to zero, near the start and further out.
        θ -> mean(modify(Weibull(1.5, θ), -0.05; link = identity)),
        θ -> var(modify(Weibull(1.5, θ), -0.4; link = identity)),
        # A break close to the end that moves.
        θ -> cdf(modify(affine(stepped; shift = θ), effect), 3.0),
        θ -> cdf(modify(gate(shifted(θ), 1.51, 2.5), effect), 2.0),
    )
    function slope(f, θ, h = 1.0e-4)
        return (8 * (f(θ + h) - f(θ - h)) - (f(θ + 2h) - f(θ - 2h))) / 12h
    end
    for f in targets
        first_order(θ) = ForwardDiff.derivative(f, θ)
        @test first_order(1.5) ≈ slope(f, 1.5) rtol = 1.0e-5
        @test ForwardDiff.derivative(first_order, 1.5) ≈
            slope(first_order, 1.5) rtol = 1.0e-4
    end
end

@testitem "a hazard that is infinite at a shifted start" begin
    using Distributions, ForwardDiff
    using ModifiedDistributions: IdentityLink, LogLink

    # A function that gives one number has a closed form to compare with.
    xs = [2.5 + 1.0e-9, 2.6, 4.0, 9.0]
    for base in (Weibull(0.1, 2.0), Weibull(0.5, 2.0), Gamma(0.4, 2.0)),
            link in (LogLink, IdentityLink)
        law(θ, effect) = modify(affine(base; shift = θ[1]), effect; link)
        numeric(θ) = cdf(law(θ, t -> θ[2]), xs)
        exact(θ) = map(x -> cdf(law(θ, θ[2]), x), xs)
        θ = [2.5, 0.2]
        @test numeric(θ) ≈ exact(θ) rtol = 1.0e-8
        @test map(x -> cdf(law(θ, t -> θ[2]), x), xs) ≈ exact(θ) rtol = 1.0e-8
        @test ForwardDiff.jacobian(numeric, θ) ≈
            ForwardDiff.jacobian(exact, θ) rtol = 1.0e-6
        @test cdf(law(θ, t -> θ[2]), 2.5) == 0
    end
end

@testitem "a hazard cut off at zero next to a shifted start" begin
    using Distributions, ForwardDiff

    # The added effect takes the hazard to zero later on, at the first shape, or
    # closer to the start than numbers can tell apart.
    for shape in (0.5, 1.05), x in (0.51, 1.0, 3.0)
        target(θ) = cdf(
            modify(
                affine(Weibull(shape, θ[1]); shift = θ[2]), -0.05;
                link = identity
            ), x
        )
        step(i) = 1.0e-6 .* (1:2 .== i)
        θ = [2.0, 0.5]
        differences = [
            (target(θ + step(i)) - target(θ - step(i))) / 2.0e-6 for i in 1:2
        ]
        @test ForwardDiff.gradient(target, θ) ≈ differences rtol = 1.0e-6
    end
end

@testitem "a modified law that is certain to occur has a gradient" begin
    using Distributions, ForwardDiff

    # By its type this base could leave some events out, but it does not.
    function law(θ)
        base = truncated(affine(Exponential(θ[1]); shift = θ[2]); upper = 4.0)
        steps = piecewise_effect(; breaks = [1.0], multipliers = [0.5, 2.0])
        return modify(modify(base, steps), 0.1)
    end
    θ = [2.0, 0.5]
    mass(θ) = occurrence_probability(law(θ))
    @test mass(θ) == 1
    @test ForwardDiff.gradient(mass, θ) == [0, 0]
    step(i) = 1.0e-5 .* (1:2 .== i)
    slopes = [
        (mean(law(θ + step(i))) - mean(law(θ - step(i)))) / 2.0e-5 for i in 1:2
    ]
    @test ForwardDiff.gradient(θ -> mean(law(θ)), θ) ≈ slopes rtol = 1.0e-6

    # The share left out is the power `exp(effect)` of the share thinned out.
    thinned(p, effect) =
        occurrence_probability(modify(thin(Exponential(1.0), p), effect))
    @test ForwardDiff.derivative(p -> thinned(p, 0.0), 1.0) ≈ 1
    @test ForwardDiff.derivative(p -> thinned(p, 0.1), 1.0) == 0
    @test ForwardDiff.derivative(p -> thinned(p, -0.1), 1.0) == Inf
end
