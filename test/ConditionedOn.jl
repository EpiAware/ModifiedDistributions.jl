@testitem "conditioned_on draws by rejection and scores with the probability" begin
    using ModifiedDistributions, Distributions, Random, QuadGK
    using ModifiedDistributions: ConditionedOn

    base = Exponential(2.0)
    d = conditioned_on(base, x -> x > 1.0; prob = b -> ccdf(b, 1.0))
    @test d isa ConditionedOn
    @test get_dist(d) === base
    @test params(d) == params(base)
    @test !is_defective(d)

    # The density is the base's, rescaled by the probability of the event, and
    # it integrates to one over the event.
    @test logpdf(d, 2.0) ≈ logpdf(base, 2.0) - log(ccdf(base, 1.0))
    @test logpdf(d, 0.5) == -Inf
    @test pdf(d, 2.0) ≈ exp(logpdf(d, 2.0))
    @test quadgk(x -> pdf(d, x), 1.0, Inf)[1] ≈ 1.0 atol = 1.0e-8

    # Draws all satisfy the event and follow the conditioned law (the mean of a
    # memoryless exponential past 1 is 1 plus its mean).
    xs = rand(Xoshiro(1), d, 20_000)
    @test all(>(1.0), xs)
    for x in (1.5, 3.0, 6.0)
        share = quadgk(t -> pdf(d, t), 1.0, x)[1]
        @test count(<=(x), xs) / length(xs) ≈ share atol = 0.01
    end
    @test mean(xs) ≈ 3.0 atol = 0.08
end

@testitem "conditioned_on takes a number for the probability" begin
    using ModifiedDistributions, Distributions

    base = Normal(0.0, 1.0)
    p = ccdf(base, 1.0)
    d = conditioned_on(base, x -> x > 1.0; prob = p)
    @test logpdf(d, 1.5) ≈ logpdf(base, 1.5) - log(p)

    # A function of the base moves with its parameters; a number does not.
    f = conditioned_on(Normal(0.5, 1.0), x -> x > 1.0; prob = b -> ccdf(b, 1.0))
    fbase = Normal(0.5, 1.0)
    @test logpdf(f, 1.5) ≈ logpdf(fbase, 1.5) - log(ccdf(fbase, 1.0))
end

@testitem "conditioned_on refuses what it cannot know" begin
    using ModifiedDistributions, Distributions, Random

    base = Exponential(2.0)

    # No probability of the event, no density.
    d = conditioned_on(base, x -> x > 1.0)
    @test_throws "pass `prob`" logpdf(d, 2.0)
    @test_throws "pass `prob`" pdf(d, 2.0)

    # The conditional cdf and quantile are not available.
    full = conditioned_on(base, x -> x > 1.0; prob = 0.6)
    for f in (cdf, logcdf, ccdf, logccdf, quantile, invlogccdf)
        @test_throws "use `rand` and `logpdf`" f(full, 2.0)
    end

    # A condition that is too rare for the number of tries is an error.
    rare = conditioned_on(base, x -> x > 1.0e6; max_tries = 20)
    @test_throws "tries" rand(Xoshiro(1), rare)

    # Bad arguments.
    for (prob, message) in (
            (0.0, "must lie in (0, 1]"), (1.5, "must lie in (0, 1]"),
            ("half", "must be a probability"),
        )
        @test_throws message conditioned_on(base, x -> x > 1.0; prob)
    end
    @test_throws "at least 1" conditioned_on(base, x -> x > 1.0; max_tries = 0)
end

@testitem "conditioned_on works for a discrete base" begin
    using ModifiedDistributions, Distributions, Random

    base = Poisson(3.0)
    d = conditioned_on(base, x -> x >= 2; prob = b -> ccdf(b, 1))
    @test logpdf(d, 3) ≈ logpdf(base, 3) - log(ccdf(base, 1))
    @test logpdf(d, 0) == -Inf
    xs = rand(Xoshiro(2), d, 1000)
    @test all(>=(2), xs)
    @test sum(x -> pdf(d, x), 2:60) ≈ 1.0 atol = 1.0e-8
end

@testitem "conditioned_on wraps a composed law and a vector law" begin
    using ModifiedDistributions, Distributions, Random
    using ComposedDistributions: sequential

    # A chain draws a record of step durations; the event receives exactly that
    # record.
    chain = sequential(:a => Gamma(2.0, 1.0), :b => Gamma(3.0, 1.0))
    d = conditioned_on(chain, r -> r.a + r.b > 6.0)
    draws = [rand(Xoshiro(i), d) for i in 1:200]
    @test all(r -> r.a + r.b > 6.0, draws)

    # Without `prob` the density is refused; with it, it is the base density
    # over the probability of the event.
    @test_throws "pass `prob`" logpdf(d, first(draws))
    scored = conditioned_on(chain, r -> r.a + r.b > 6.0; prob = 0.3)
    x = first(draws)
    @test logpdf(scored, x) ≈ logpdf(chain, x) - log(0.3)
    @test logpdf(scored, (a = 0.1, b = 0.1)) == -Inf

    # A vector law takes the same event on its draw.
    mv = product_distribution([Normal(0.0, 1.0), Normal(1.0, 2.0)])
    c = conditioned_on(mv, v -> sum(v) > 1.0; prob = 0.5)
    y = rand(Xoshiro(1), c)
    @test sum(y) > 1.0
    @test logpdf(c, y) ≈ logpdf(mv, y) - log(0.5)
    @test logpdf(c, [-5.0, -5.0]) == -Inf
end
