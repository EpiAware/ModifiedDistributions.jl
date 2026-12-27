# `censored` of a law that may never happen: with an upper limit, an event that
# never happens is recorded as the limit.

@testitem "an event that never happens is recorded as the limit" begin
    using Distributions, Random

    base, share = Normal(30.0, 4.0), 0.7
    seen = thin(base, share)
    chance(t) = 0.5 + 0.3 * exp(-t)
    delay = Gamma(2.0, 1.0)
    laws = (
        "limit" => censored(seen; upper = 40.0),
        "both limits" => censored(seen; lower = 24.0, upper = 40.0),
        "days" => censored(thin(Poisson(5.0), share); upper = 9),
        "function" => censored(thin(delay, chance); upper = 5.0),
        "gate" => censored(gate(delay, 0.5, 3.0); upper = 5.0),
        "affine" => censored(affine(seen; shift = 1.0); upper = 40.0),
        "affine outside" => affine(
            censored(seen; upper = 40.0); scale = 2.0
        ),
        "cut above" => truncated(censored(seen; upper = 40.0); upper = 45.0),
        "cut below" => truncated(censored(seen; upper = 40.0); lower = 25.0),
        "modified" => modify(censored(thin(delay, share); upper = 5.0), 0.3),
    )
    n = 20_000
    for (name, d) in laws
        @testset "$name" begin
            limit = maximum(d)
            draws = rand(Xoshiro(1), d, n)
            @test draws isa Vector{<:Real}
            @test rand(Xoshiro(1), d) isa Real
            # Draws, density and quantiles describe one law.
            @test maximum(draws) == limit
            @test count(==(limit), draws) / n ≈ pdf(d, limit) atol = 0.015
            for p in (0.1, 0.3, 0.5)
                q = quantile(d, p)
                @test cdf(d, q) >= p - 1.0e-6
                @test count(<=(q), draws) / n ≈ cdf(d, q) atol = 0.015
            end
            @test quantile(d, 1 - 0.5 * pdf(d, limit)) == limit
            @test quantile(d, 1.0) == limit
            @test cdf(d, limit) ≈ 1
            @test logccdf(d, limit) == -Inf
            @test occurrence_probability(d) ≈ 1
        end
    end

    d = censored(seen; upper = 40.0)
    @test pdf(d, 40.0) ≈ 1 - share * cdf(base, 40.0)
    @test quantile(d, 0.35) ≈ quantile(base, 0.5)
    @test median(d) ≈ quantile(base, 0.5 / share)
    @test median(censored(thin(base, 0.3); upper = 40.0)) == 40.0
    @test_throws DomainError quantile(d, 1.5)
    # A law that always happens is as Distributions has it.
    sure = censored(affine(base; shift = 1.0); upper = 32.0)
    plain = censored(base + 1.0; upper = 32.0)
    for p in (0.0, 0.2, 0.6, 1.0)
        @test quantile(sure, p) ≈ quantile(plain, p)
    end
    @test rand(Xoshiro(2), sure, 5) ≈ rand(Xoshiro(2), plain, 5)

    # With no upper limit the event may still never happen.
    open_ended = censored(seen; lower = 24.0)
    @test occurrence_probability(open_ended) ≈ share
    @test cdf(open_ended, Inf) ≈ share
    @test_throws DomainError quantile(open_ended, 0.8)
    @test any(ismissing, [rand(Xoshiro(i), open_ended) for i in 1:20])
end
