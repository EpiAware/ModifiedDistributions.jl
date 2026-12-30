# Sums over a law whose density jumps or has a corner, against integrals written
# out by hand that use nothing from the package.

@testsnippet DensityBreaks begin
    using ConvolvedDistributions, Distributions, QuadGK
    using ConvolvedDistributions: density_breaks

    # A Weibull(1.5, 2) and a Gamma(2, 1).
    hazard(t) = t <= 0 ? 0.0 : 0.75 * sqrt(t / 2)
    cumhaz(t) = t <= 0 ? 0.0 : (t / 2)^1.5
    weibull = Weibull(1.5, 2.0)
    other = Gamma(2.0, 1.0)
    other_pdf(t) = t <= 0 ? 0.0 : t * exp(-t)
    other_cdf(t) = t <= 0 ? 0.0 : 1 - (1 + t) * exp(-t)

    # The density of a hazard that is `steps[i]` times as high after `breaks`.
    function stepped(breaks, steps, h = hazard, H = cumhaz)
        edges = [0.0; breaks; Inf]
        return function (t)
            t > 0 || return 0.0
            total = sum(eachindex(steps)) do i
                steps[i] * max(H(min(t, edges[i + 1])) - H(edges[i]), 0.0)
            end
            return steps[count(<=(t), breaks) + 1] * h(t) * exp(-total)
        end
    end

    integrate(f, lo, hi, points) = quadgk(
        f, unique(sort!([lo; hi; filter(p -> lo < p < hi, points)]))...;
        rtol = 1.0e-12, atol = 1.0e-15
    )[1]
    # The default solver of ConvolvedDistributions is within 1e-10 here, and off
    # by 1e-6 or more where it does not know the breaks.
    function check_sum(d, f, points; upper = Inf)
        total = convolved(d, other)
        for z in (0.8, 2.0, 4.0, 7.0)
            hi = min(z, upper)
            @test pdf(total, z) ≈ integrate(
                t -> f(t) * other_pdf(z - t), 0.0, hi, points
            ) atol = 1.0e-9
            @test cdf(total, z) ≈ integrate(
                t -> f(t) * other_cdf(z - t), 0.0, hi, points
            ) atol = 1.0e-9
        end
    end
    steps(breaks, multipliers) = piecewise_effect(; breaks, multipliers)
end

@testitem "a sum over a law with steps" setup = [DensityBreaks] begin
    breaks, multipliers, chances = [1.0, 3.0], [1.0, 2.0, 0.5], [0.2, 0.9, 0.4]
    stepped_law = modify(weibull, steps(breaks, multipliers))
    f = stepped(breaks, multipliers)
    chance(t) = chances[count(<=(t), breaks) + 1]
    plain = stepped(Float64[], [1.0])
    gated = stepped(breaks, [0.0, 1.0, 0.0])

    @test density_breaks(stepped_law) == breaks
    check_sum(stepped_law, f, breaks)
    @test density_breaks(gate(weibull, 1.0, 3.0)) == breaks
    check_sum(gate(weibull, 1.0, 3.0), gated, breaks)
    thinned = thin(weibull, breaks, chances)
    @test density_breaks(thinned) == breaks
    check_sum(thinned, t -> chance(t) * plain(t), breaks)

    # The breaks move with an affine law and stay under any other layer.
    moved = affine(gate(weibull, 1.0, 3.0); scale = 0.5, shift = 0.25)
    @test density_breaks(moved) == [0.75, 1.75]
    check_sum(moved, t -> 2 * gated(2 * (t - 0.25)), [0.75, 1.75])
    check_sum(
        modify(stepped_law, 0.4), stepped(breaks, exp(0.4) .* multipliers),
        breaks
    )
    # Two layers with a break in the same place.
    both = thin(stepped_law, breaks, chances)
    @test sort(unique(density_breaks(both))) == breaks
    check_sum(both, t -> chance(t) * f(t), breaks)
end

@testitem "breaks at the ends of the support" setup = [DensityBreaks] begin
    # Neither is a jump inside the support, so only the middle one is listed.
    top = 3.0
    law = modify(
        truncated(weibull; upper = top),
        steps([0.0, 1.0, top], [5.0, 1.0, 2.0, 7.0])
    )
    @test density_breaks(law) == [1.0]
    left(t) = (exp(-cumhaz(t)) - exp(-cumhaz(top))) / (1 - exp(-cumhaz(top)))
    base(t) = hazard(t) * exp(-cumhaz(t)) / (1 - exp(-cumhaz(top)))
    # From 1 on the survival is the square of what it was, over that at 1.
    f(t) = t < 1 ? base(t) : 2 * base(t) * left(t) / left(1.0)
    check_sum(law, f, [1.0]; upper = top)
    # A step of size zero can have a derivative, so it is listed.
    @test density_breaks(modify(weibull, steps([1.0], [2.0, 2.0]))) == [1.0]
end

@testitem "a sum over a hazard that is cut off at zero" setup = [
    DensityBreaks,
] begin
    # The hazard passes 0.5 here, and the density is zero before.
    start = 2 * (0.5 / 0.75)^2
    f(t) = t <= start ? 0.0 :
        (hazard(t) - 0.5) * exp(cumhaz(start) - cumhaz(t) + (t - start) / 2)
    for effect in (-0.5, t -> -0.5)
        law = modify(weibull, effect; link = identity)
        @test density_breaks(law) ≈ [start]
        check_sum(law, f, [start])
    end
    @test density_breaks(modify(weibull, 0.5; link = identity)) == ()
    @test density_breaks(modify(weibull, t -> 0.5)) == ()
end

@testitem "a sum of two laws with steps" setup = [DensityBreaks] begin
    f = stepped([1.0, 3.0], [1.0, 2.0, 0.5])
    g = stepped(
        [1.0, 2.0], [1.0, 3.0, 0.4], t -> 0.5, t -> max(t, 0.0) / 2
    )
    total = convolved(
        modify(weibull, steps([1.0, 3.0], [1.0, 2.0, 0.5])),
        modify(Exponential(2.0), steps([1.0, 2.0], [1.0, 3.0, 0.4]))
    )
    # At 2, 3, 4 and 5 a break of one part meets a break of the other.
    for z in (1.5, 2.0, 3.0, 3.5, 4.0, 5.0, 6.0)
        @test pdf(total, z) ≈ integrate(
            t -> f(t) * g(z - t), 0.0, z, [1.0, 3.0, z - 1, z - 2]
        ) atol = 1.0e-12
    end
end
