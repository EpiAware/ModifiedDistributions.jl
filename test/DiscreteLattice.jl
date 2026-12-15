# The discrete per-bin path uses the law's own support points, so a non-unit or
# irregular lattice works as well as the integers.

@testitem "Discrete modify: irregular lattice (DiscreteNonParametric)" begin
    using ModifiedDistributions, Distributions, Random

    pts = [0.0, 0.3, 1.1, 2.0, 5.0]
    probs = [0.1, 0.2, 0.3, 0.25, 0.15]
    base = DiscreteNonParametric(pts, probs)
    link = ModifiedDistributions.LogitLink

    # No effect reproduces the base masses on the base's own points.
    d0 = modify(base, zeros(5); link)
    for (x, p) in zip(pts, probs)
        @test pdf(d0, x) ≈ p
    end
    @test cdf(d0, 5.0) ≈ 1.0
    @test cdf(d0, 1.5) ≈ sum(probs[1:3])
    @test cdf(d0, -1.0) == 0.0

    # A positive per-bin effect moves mass earlier and keeps a proper law.
    d = modify(base, fill(0.8, 5); link)
    masses = [pdf(d, x) for x in pts]
    @test sum(masses) ≈ 1.0
    @test masses[1] > probs[1]
    @test cdf(d, 5.0) ≈ 1.0

    # Sampling and inversion land on the lattice points.
    xs = rand(MersenneTwister(1), d, 20_000)
    @test all(in(pts), xs)
    @test count(==(pts[1]), xs) / length(xs) ≈ masses[1] atol = 0.02
    for lp in (-0.1, -1.0, -5.0)
        @test invlogccdf(d, lp) in pts
    end
    @test invlogccdf(d, 0.0) == pts[1]
    @test invlogccdf(d, -Inf) == pts[end]
end

@testitem "Discrete modify: regular non-unit lattice" begin
    using ModifiedDistributions, Distributions, Random

    # A geometric law on the lattice 0, 0.5, 1, ...: `_lattice_step` is the
    # one hook a regular lattice needs, as for an interval-censored law.
    struct HalfLattice <: DiscreteUnivariateDistribution
        q::Float64
    end
    Distributions.minimum(::HalfLattice) = 0.0
    Distributions.maximum(::HalfLattice) = Inf
    Distributions.insupport(::HalfLattice, x::Real) = x >= 0 && isinteger(2x)
    function Distributions.pdf(d::HalfLattice, x::Real)
        return insupport(d, x) ? (1 - d.q) * d.q^round(Int, 2x) : 0.0
    end
    Distributions.logpdf(d::HalfLattice, x::Real) = log(pdf(d, x))
    function Distributions.cdf(d::HalfLattice, x::Real)
        return x < 0 ? 0.0 : 1 - d.q^(floor(Int, 2x) + 1)
    end
    Distributions.params(d::HalfLattice) = (d.q,)
    ModifiedDistributions._lattice_step(::HalfLattice) = 0.5

    base = HalfLattice(0.6)
    n = 40
    grid = 0.5 .* (0:(n - 1))
    d0 = modify(base, zeros(n); link = ModifiedDistributions.LogitLink)

    # The masses follow the half-step points, not the integers.
    for x in (0.0, 0.5, 1.0, 2.5)
        @test pdf(d0, x) ≈ pdf(base, x) rtol = 1.0e-6
    end
    @test cdf(d0, grid[end]) ≈ 1.0
    @test cdf(d0, 1.0) ≈ sum(pdf(base, g) for g in 0:0.5:1.0) rtol = 1.0e-6

    # A per-bin effect gives masses that sum to one (not more).
    d = modify(base, fill(0.5, n); link = ModifiedDistributions.LogitLink)
    @test sum(pdf(d, g) for g in grid) ≈ 1.0
    xs = rand(MersenneTwister(2), d, 10_000)
    @test all(x -> x in grid, xs)
    @test count(==(0.5), xs) / length(xs) ≈ pdf(d, 0.5) atol = 0.02
end

@testitem "Discrete modify: integer lattice is unchanged" begin
    using ModifiedDistributions, Distributions, Random

    base = Poisson(2.0)
    n = 15
    d0 = modify(base, zeros(n); link = ModifiedDistributions.LogitLink)
    for k in 0:5
        @test pdf(d0, k) ≈ pdf(base, k) rtol = 1.0e-6
    end
    @test cdf(d0, 3) ≈ sum(pdf(base, k) for k in 0:3) rtol = 1.0e-6
    d = modify(base, fill(0.4, n); link = ModifiedDistributions.LogitLink)
    @test sum(pdf(d, k) for k in 0:(n - 1)) ≈ 1.0
    xs = rand(MersenneTwister(3), d, 5_000)
    @test all(x -> x in 0:(n - 1), xs)
    @test invlogccdf(d, -Inf) == n - 1
end

@testitem "Discrete modify: interval-censored law" begin
    using ModifiedDistributions, Distributions, CensoredDistributions, Random

    logit = ModifiedDistributions.LogitLink

    # A regular interval width steps the support points by that width.
    ic = interval_censored(Gamma(2.0, 1.0), 0.5)
    n = 12
    grid = 0.5 .* (0:(n - 1))
    d0 = modify(ic, zeros(n); link = logit)
    for x in grid[1:4]
        @test pdf(d0, x) ≈ pdf(ic, x) rtol = 1.0e-6
    end
    d = modify(ic, fill(0.4, n); link = logit)
    @test sum(pdf(d, g) for g in grid) ≈ 1.0
    @test cdf(d, grid[end]) ≈ 1.0
    xs = rand(MersenneTwister(1), d, 2_000)
    @test all(x -> x in grid, xs)

    # Arbitrary boundaries list their own support points.
    ic2 = interval_censored(Gamma(2.0, 1.0), [0.0, 1.0, 2.5, 4.0])
    pts = support(ic2)
    @test pts == [0.0, 1.0, 2.5, 4.0]
    d2 = modify(ic2, zeros(length(pts)); link = logit)
    for b in pts
        @test pdf(d2, b) ≈ pdf(ic2, b) rtol = 1.0e-6
    end
    d3 = modify(ic2, fill(0.3, length(pts)); link = logit)
    @test sum(pdf(d3, b) for b in pts) ≈ 1.0

    # An affine map keeps the mass of a bin on its mapped point only.
    a = affine(ic; scale = 2.0)
    @test logpdf(a, 1.0) ≈ logpdf(ic, 0.5)
    @test logpdf(a, 0.5) == -Inf
end
