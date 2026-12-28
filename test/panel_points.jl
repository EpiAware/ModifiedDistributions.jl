# ConvolvedDistributions asks for a few quantiles of a law at once, to place the
# panels of an integral. It needs them to 1% of the distance from the end.
@testitem "panel points come from one pass and are near the quantiles" begin
    using ConvolvedDistributions: panel_points
    using Distributions
    using ModifiedDistributions: occurrence_probability

    fading(t) = 0.3 / (1 + t)
    levels = (1.0e-8, 1.0e-4, 0.1, 0.5, 0.9, 1 - 1.0e-4, 1 - 1.0e-8)
    laws = (
        tilt(LogNormal(1.0, 0.5), -0.2), tilt(Weibull(0.7, 2.0), -0.5),
        tilt(truncated(Normal(3.0, 0.02); lower = 0), -0.5),
        tilt(affine(LogNormal(0.0, 1.2); shift = 2.0), -0.3),
        # Defective, bounded, and heavy in the tail.
        thin(LogNormal(0.0, 2.0), t -> 1 / (1 + t)),
        thin(Beta(0.5, 0.5), t -> 0.2 + 0.5 * t),
        modify(LogNormal(0.0, 1.2), fading), modify(Normal(3.0, 0.02), fading),
        modify(LogNormal(1.0, 0.5), -0.05; link = identity),
        # A point mass keeps the search.
        thin(censored(LogNormal(1.0, 0.5); lower = 1.0), t -> exp(-0.1 * t)),
    )
    for d in laws
        points = @inferred panel_points(d, levels)
        exact = map(p -> quantile(d, p * occurrence_probability(d)), levels)
        lo, hi = extrema(d)
        for (point, q) in zip(points, exact)
            below = isfinite(lo) ? q - lo : abs(q - exact[4])
            above = isfinite(hi) ? hi - q : Inf
            room = min(below, above)
            @test abs(point - q) <= 0.01 * max(room, 1.0e-3)
        end
        minimum(d) == 1 || @test allunique(points)
    end
end

@testitem "a sum with an integrated law is found in its quantiles' panels" begin
    using ConvolvedDistributions: convolved
    using Distributions, QuadGK

    window = Uniform(0.0, 1.0)
    for d in (
            tilt(LogNormal(1.0, 0.5), -0.2),
            thin(LogNormal(0.0, 1.2), t -> exp(-0.1 * t)),
            modify(Normal(3.0, 0.02), t -> 0.3 / (1 + t)),
        )
        total = convolved(d, window)
        x = quantile(d, 0.3) + 0.6
        @test cdf(total, x) ≈
            quadgk(u -> cdf(d, x - u), 0, 0.5, 0.6, 1; rtol = 1.0e-9)[1] rtol =
            1.0e-7
        @test pdf(total, x) ≈ cdf(d, x) - cdf(d, x - 1) rtol = 1.0e-7
    end
end
