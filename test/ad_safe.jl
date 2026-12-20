@testitem "bracketed inversion: the Newton step restores the derivative" begin
    using Distributions, ForwardDiff
    using ModifiedDistributions: _bracketed_quantile, _bracketed_invlogccdf

    # In the interior the step leaves the value at the quantile and carries
    # its derivative: a LogNormal quantile is `exp(μ + σ z)`, so its
    # derivative with respect to `μ` is the quantile itself.
    q(μ) = _bracketed_quantile(LogNormal(μ, 0.5), 0.4)
    @test q(1.0) ≈ quantile(LogNormal(1.0, 0.5), 0.4)
    @test ForwardDiff.derivative(q, 1.0) ≈ q(1.0) rtol = 1.0e-8

    # An Exponential with scale `θ` has `invlogccdf(d, lp) = -θ lp`.
    x(θ) = _bracketed_invlogccdf(Exponential(θ), -2.0)
    @test x(1.5) ≈ 3.0
    @test ForwardDiff.derivative(x, 1.5) ≈ 2.0
end

@testitem "bracketed inversion: a support edge returns the bracketed root" begin
    using Distributions, ForwardDiff
    using ModifiedDistributions: _bracketed_quantile, _bracketed_invlogccdf

    # At `p = 1` the bracketed root is the upper support bound, where a
    # symmetric triangle has zero density, so the step is skipped and the
    # root is returned unchanged with a finite derivative rather than a NaN.
    top(μ) = _bracketed_quantile(SymTriangularDist(μ, 1.0), 1.0)
    @test top(0.5) == 1.5
    @test isfinite(ForwardDiff.derivative(top, 0.5))

    # At an infinite upper edge the residual is not finite, so the step is
    # skipped there too.
    hi(θ) = _bracketed_quantile(Exponential(θ), 1.0)
    @test hi(1.5) == Inf
    @test ForwardDiff.derivative(hi, 1.5) == 0.0

    # The log-survival form skips the step when the slope is not usable.
    edge(θ) = _bracketed_invlogccdf(Exponential(θ), -Inf)
    @test edge(1.5) == Inf
    @test ForwardDiff.derivative(edge, 1.5) == 0.0
end
