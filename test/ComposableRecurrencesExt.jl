@testitem "ComposableRecurrences extension: loads" begin
    using ModifiedDistributions, ComposableRecurrences, CensoredDistributions
    @test Base.get_extension(
        ModifiedDistributions, :ModifiedDistributionsComposableRecurrencesExt
    ) !== nothing
end

@testitem "ComposableRecurrences: thin scales the inner masses" begin
    using ModifiedDistributions, Distributions
    using ComposableRecurrences, CensoredDistributions
    using ComposableRecurrences: delay_masses

    g = Gamma(2.0, 1.0)
    base = delay_masses(g, 8)
    @test delay_masses(thin(g, 0.3), 8) ≈ 0.3 .* base
    @test sum(delay_masses(thin(g, 0.3), 8)) ≈ 0.3 * sum(base)

    # `width` passes through.
    @test delay_masses(thin(g, 0.5), 4; width = 2) ≈ 0.5 .* delay_masses(g, 4; width = 2)

    # A discrete delay: the pmf summed per lag, scaled by the factor.
    p = Poisson(3.0)
    @test delay_masses(thin(p, 0.4), 6) ≈ 0.4 .* delay_masses(p, 6)

    # The thinned law is defective, so its kernel sums to p times the inner one
    # (the mass the inner kernel holds, scaled by the thinning probability).
    long = delay_masses(thin(Gamma(2.0, 1.0), 0.3), 60)
    @test sum(long) ≈ 0.3 * sum(delay_masses(Gamma(2.0, 1.0), 60))
    @test sum(long) ≈ 0.3 atol = 1.0e-3
end

@testitem "ComposableRecurrences: nested wrappers keep the thin factor" begin
    using ModifiedDistributions, Distributions
    using ComposableRecurrences, CensoredDistributions
    using ComposableRecurrences: delay_masses

    g = Gamma(2.0, 1.0)
    # An affine shift moves the masses; a thin beneath it still scales them.
    a = affine(g; scale = 2.0)
    @test delay_masses(affine(thin(g, 0.3); scale = 2.0), 10) ≈
        0.3 .* delay_masses(a, 10)

    # Factors multiply through several layers.
    nested = thin(affine(thin(g, 0.5); scale = 2.0), 0.4)
    @test delay_masses(nested, 10) ≈ 0.2 .* delay_masses(a, 10)

    # A modified or weighted leaf under a thin.
    m = modify(g, 0.3)
    @test delay_masses(thin(m, 0.5), 10) ≈ 0.5 .* delay_masses(m, 10)

    @test delay_masses(ModifiedDistributions.weight(thin(g, 0.5), 2.0), 10) ≈
        0.5 .* delay_masses(g, 10)

    # No thin: the wrapper matches the generic path.
    @test delay_masses(a, 10) ≈ delay_masses(affine(g; scale = 2.0), 10)
end

@testitem "ComposableRecurrences: ops without a mass meaning throw" begin
    using ModifiedDistributions, Distributions
    using ComposableRecurrences, CensoredDistributions
    using ComposableRecurrences: delay_masses

    g = Gamma(2.0, 1.0)
    @test_throws ArgumentError delay_masses(cumulative(g), 5)
    @test_throws ArgumentError delay_masses(thin(cumulative(g), 0.5), 5)
    @test_throws ArgumentError delay_masses(affine(cumulative(g); scale = 2.0), 5)
end

@testitem "ComposableRecurrences: a thin leaf inside Convolution, with ForwardDiff" begin
    using ModifiedDistributions, Distributions
    using ComposableRecurrences, CensoredDistributions
    import ForwardDiff
    using ComposableRecurrences: Convolution

    x = [0.0, 1.0, 3.0, 6.0, 8.0, 5.0, 2.0, 1.0]
    c = Convolution(thin(Gamma(2.0, 1.0), 0.5); lags = 5)
    c_full = Convolution(Gamma(2.0, 1.0); lags = 5)
    @test c(x) ≈ 0.5 .* c_full(x)

    f = θ -> sum(Convolution(thin(Gamma(θ[1], θ[2]), θ[3]); lags = 5)(x))
    θ0 = [2.0, 1.0, 0.5]
    g = ForwardDiff.gradient(f, θ0)
    @test all(isfinite, g)
    h = 1.0e-6
    fd = map(eachindex(θ0)) do i
        e = zeros(length(θ0))
        e[i] = h
        (f(θ0 .+ e) - f(θ0 .- e)) / (2h)
    end
    @test g ≈ fd rtol = 1.0e-4
end

@testitem "ComposableRecurrences: discrete wrappers, Recurrence and ambiguity" begin
    using ModifiedDistributions, Distributions, Test
    using ComposableRecurrences, CensoredDistributions
    using ComposableRecurrences: delay_masses, Recurrence

    p = Poisson(3.0)
    # An integer affine of a discrete delay moves the mass on whole lags.
    a = affine(p; scale = 2.0, shift = 1.0)
    @test delay_masses(thin(a, 0.5), 8) ≈ 0.5 .* delay_masses(a, 8)
    # A non-integer scale would drop mass off the lags, so it errors.
    @test_throws ArgumentError delay_masses(affine(p; scale = 1.5), 6)

    # A per-bin modified discrete delay under a thin.
    dm = modify(DiscreteUniform(0, 4), [0.3, -0.2, 0.1, 0.0, 0.0]; link = :logit)
    @test delay_masses(thin(dm, 0.4), 6) ≈ 0.4 .* delay_masses(dm, 6)


    # A weight, including a missing one, does not move the masses.
    @test delay_masses(ModifiedDistributions.weight(Gamma(2.0, 1.0), 2.0), 6) ≈
        delay_masses(Gamma(2.0, 1.0), 6)
    @test delay_masses(ModifiedDistributions.weight(Gamma(2.0, 1.0)), 6) ≈
        delay_masses(Gamma(2.0, 1.0), 6)

    # A thin leaf in a Recurrence (lag 1 onwards).
    g = Gamma(2.0, 1.0)
    r = Recurrence(thin(g, 0.5); lags = 5)
    r_full = Recurrence(g; lags = 5)
    @test r.kernel ≈ 0.5 .* r_full.kernel

    # No `delay_masses` method ambiguities between the two packages (other
    # ambiguities in the test environment come from unrelated packages).
    ambiguous = Test.detect_ambiguities(
        ModifiedDistributions, ComposableRecurrences; recursive = true
    )
    @test isempty(
        filter(pair -> any(m -> m.name === :delay_masses, pair), ambiguous)
    )
end

@testitem "ComposableRecurrences: thin leaf inside ComposedDistributions trees (#412 rule)" begin
    using ModifiedDistributions, Distributions
    using ComposableRecurrences, CensoredDistributions, ComposedDistributions
    using ComposableRecurrences: delay_masses
    import EpiAwareADTools

    # In a Sequential chain the leaf's own masses are used, so the thin factor
    # scales every event that depends on it.
    series = [0.0, 1.0, 3.0, 6.0, 8.0, 5.0, 2.0, 1.0, 0.0, 0.0]
    chain = sequential(
        :onset_admit => thin(Gamma(2.0, 1.0), 0.5), :admit_death => LogNormal(0.5, 0.4)
    )
    plain = sequential(
        :onset_admit => Gamma(2.0, 1.0), :admit_death => LogNormal(0.5, 0.4)
    )
    ops = event_convolutions(chain; lags = 10)
    ops_plain = event_convolutions(plain; lags = 10)
    for ev in keys(ops)
        @test ops[ev](series) ≈ 0.5 .* ops_plain[ev](series)
    end

    # A plain race compiles, and so does one with an affine cause.
    @test event_convolutions(
        compete(:death => Gamma(2.0, 3.0), :recover => Gamma(3.0, 2.0)); lags = 10
    ) isa NamedTuple
    wrapped = compete(
        :death => affine(Gamma(2.0, 3.0); scale = 2.0), :recover => Gamma(3.0, 2.0)
    )
    @test event_convolutions(wrapped; lags = 10) isa NamedTuple

    # The wrappers still expose the AD hook the race relies on.
    for cause in (
            thin(Gamma(2.0, 3.0), 0.5),
            affine(Gamma(2.0, 3.0); scale = 2.0),
            ModifiedDistributions.weight(Gamma(2.0, 3.0), 2.0),
        )
        @test EpiAwareADTools.primal_distribution(cause) isa UnivariateDistribution
    end

    # A defective cause in a race (a gated or thinned law, both defective): the
    # death kernel matches a Monte Carlo race on the same laws. `rand` of the
    # defective cause is `missing` when the event never occurs, so it never wins
    # the race.
    using Random
    rec = Gamma(3.0, 2.0)
    for dead in (
            modify(LogNormal(1.5, 0.5), -0.2; link = identity),
            thin(Gamma(2.0, 3.0), 0.5),
        )
        @test is_defective(dead)
        race_d = compete(:death => dead, :recover => rec)
        kernel = event_convolutions(race_d; lags = 40).death(vcat(1.0, zeros(39)))
        rng = Xoshiro(20261213)
        n = 200_000
        counts = zeros(40)
        for _ in 1:n
            td = rand(rng, dead)
            tr = rand(rng, rec)
            # The kernel censors the primary event as uniform within its day, so
            # the observed lag is the delay plus that offset, floored.
            k = ismissing(td) ? 0 : floor(Int, td + rand(rng)) + 1
            if !ismissing(td) && td < tr && k <= 40
                counts[k] += 1
            end
        end
        @test kernel ≈ counts ./ n atol = 0.003
        @test sum(kernel) ≈ sum(counts) / n atol = 0.003
    end
end

@testitem "Shared generics: no export clash with Composed and Censored" begin
    using Distributions
    using ModifiedDistributions
    using ComposedDistributions
    using CensoredDistributions
    import ConvolvedDistributions

    # Packages that export a same-named function raise an ambiguity error on
    # use. Each name must resolve to the ConvolvedDistributions generic.
    @test occurrence_probability(Normal(0, 1)) == 1.0
    @test get_dist(Normal(0, 1)) isa Normal
    @test get_dist_recursive(affine(Normal(0, 1); scale = 2.0)) isa Normal
    for name in (:occurrence_probability, :get_dist, :get_dist_recursive)
        generic = getproperty(ConvolvedDistributions, name)
        @test getproperty(ModifiedDistributions, name) === generic
        for mod in (ComposedDistributions, CensoredDistributions)
            isdefined(mod, name) && @test getproperty(mod, name) === generic
        end
    end
end

@testitem "ComposableRecurrences: thin over a CensoredDistributions law" begin
    using ModifiedDistributions, Distributions
    using ComposableRecurrences, CensoredDistributions
    using ComposableRecurrences: delay_masses

    # An interval-censored law has its own `delay_masses` and a value support
    # that is neither continuous nor discrete; a thin over it scales those.
    ic = interval_censored(Gamma(2.0, 1.0), 1.0)
    @test delay_masses(thin(ic, 0.5), 6) ≈ 0.5 .* delay_masses(ic, 6)
    @test delay_masses(thin(thin(ic, 0.5), 0.4), 6) ≈ 0.2 .* delay_masses(ic, 6)

    # Other wrappers over such a law have no generic masses and say so.
    @test_throws ArgumentError delay_masses(affine(ic; scale = 2.0), 6)
end

@testitem "A likelihood weight does not change a race or a mixture (branch_logdensity)" begin
    using ModifiedDistributions, Distributions, Random
    using ComposedDistributions, CensoredDistributions
    using ComposedDistributions: branch_logdensity

    # The weight lives in the record likelihood only. A weighted cause races
    # on its model density, so the race matches a Monte Carlo of the unweighted
    # laws and the weighted and unweighted races agree.
    base = Gamma(2.0, 3.0)
    rec = Gamma(3.0, 2.0)
    race = compete(:death => weight(base, 2.0), :recover => rec)
    plain = compete(:death => base, :recover => rec)

    rng = Xoshiro(20261214)
    n = 400_000
    td = rand(rng, base, n)
    tr = rand(rng, rec, n)
    p_death = count(td .< tr) / n
    @test probs(race)[1] ≈ p_death atol = 0.004
    @test collect(probs(race)) ≈ collect(probs(plain))
    for t in (2.0, 5.0, 10.0)
        mc = count(min.(td, tr) .<= t) / n
        @test cdf(race, t) ≈ mc atol = 0.004
        @test cdf(race, t) ≈ cdf(plain, t)
    end

    # The model density ignores the weight, through the other wrappers too.
    @test branch_logdensity(weight(base, 2.0), 4.0) == logpdf(base, 4.0)
    @test logpdf(weight(base, 2.0), 4.0) != logpdf(base, 4.0)
    wa = affine(weight(base, 2.0); scale = 2.0, shift = 1.0)
    @test branch_logdensity(wa, 5.0) ≈ logpdf(affine(base; scale = 2.0, shift = 1.0), 5.0)
    # A thin keeps its probability in the model density (it is a defective law).
    @test branch_logdensity(thin(weight(base, 2.0), 0.5), 4.0) ≈ log(0.5) + logpdf(base, 4.0)

    # A weighted Resolve branch: the marginal density is the branch-probability
    # mixture of the model densities, and matches the derivative of its cdf.
    other = Gamma(2.0, 1.5)
    r = resolve(:a => (weight(base, 2.0), 0.3), :b => other)
    for t in (1.0, 3.0, 6.0)
        mixture = 0.3 * pdf(base, t) + 0.7 * pdf(other, t)
        @test pdf(r, t) ≈ mixture rtol = 1.0e-8
        h = 1.0e-5
        @test pdf(r, t) ≈ (cdf(r, t + h) - cdf(r, t - h)) / (2h) rtol = 1.0e-4
    end
end
