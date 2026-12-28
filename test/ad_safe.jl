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

# The start of a shifted law moves with the shift, so a density can be read
# exactly there. It is zero with no derivative, and not `NaN`.
@testitem "densities at the start of a shifted law have a derivative" begin
    using Distributions, EpiAwareADTools, ForwardDiff
    using ModifiedDistributions: tilt

    effect = piecewise_effect(; breaks = [4.0], multipliers = [0.5, 1.5])
    wrappers = (
        identity, d -> weight(d, 3.0), d -> thin(d, 0.4),
        d -> affine(d; scale = 0.5, shift = 1.0),
    )
    # These take a continuous law.
    continuous = (
        d -> modify(d, 0.3), d -> modify(d, 0.3; link = identity),
        d -> thin(d, t -> 0.4), d -> modify(d, effect),
        d -> conditioned_on(d, <(9.0); prob = 0.5),
    )
    batched(d, x) = only(logpdf(d, [x]))
    densities = (pdf, logpdf, pdf_ad_safe, logpdf_ad_safe)
    function test_start(law, wrap, densities, shift; move = affine)
        build(scale, shift) = wrap(move(law; scale, shift))
        d = build(2.0, shift)
        at = minimum(d)
        for f in densities
            in_shift(s) = f(build(2.0, s), at)
            in_scale(c) = f(build(c, shift), at)
            in_point(x) = f(d, x)
            @test in_shift(shift) == f(d, at)
            @test !isnan(ForwardDiff.derivative(in_shift, shift))
            @test !isnan(ForwardDiff.derivative(in_scale, 2.0))
            @test !isnan(ForwardDiff.derivative(in_point, at))
        end
        return nothing
    end
    move(law; scale, shift) = scale * law + shift
    laws = (Gamma(2.0, 1.5), LogNormal(1.0, 0.5), Weibull(2.0, 1.5))
    for shift in (1.0, -1.0, 0.3)
        for law in laws, wrap in (wrappers..., continuous...)
            test_start(law, wrap, densities, shift)
        end
        for wrap in wrappers
            test_start(Poisson(2.0), wrap, densities, shift)
        end
        for law in laws, wrap in wrappers[1:3]
            test_start(law, wrap, (batched,), shift)
        end
        # A law that Distributions moves is as good inside a wrapper.
        for law in laws, wrap in (wrappers[2:end]..., continuous...)
            test_start(law, wrap, densities, shift; move)
        end
        for law in laws, wrap in wrappers[2:3]
            test_start(law, wrap, (batched,), shift; move)
        end
    end

    d = tilt(affine(Gamma(2.0, 1.5); shift = 1.0), 0.1)
    @test ForwardDiff.derivative(x -> pdf(d, x), 1.0) == 0.0

    # Inside the support the scale is part of the density.
    law = affine(Gamma(2.0, 1.5); scale = 2.0, shift = -0.3)
    @test logpdf_ad_safe(law, 2.0) ≈ logpdf(Gamma(2.0, 1.5), 1.15) - log(2)
    @test pdf_ad_safe(affine(Poisson(2.0); scale = 0.5, shift = 0.25), 1.25) ==
        pdf(Poisson(2.0), 2)
end

# The densities a quadrature reads at the start of a delay. The stock `pdf` and
# `logpdf` can have a `NaN` derivative there.
@testitem "AD-safe densities have a derivative at the start of a law" begin
    using Distributions, EpiAwareADTools, ForwardDiff
    using ModifiedDistributions: tilt

    # Empty at the start, and not. The formula for a shape of one takes a log of
    # zero there.
    laws = (
        θ -> Gamma(1 + θ, θ), θ -> LogNormal(θ, 0.5), θ -> Exponential(θ),
        θ -> Gamma(1.0, θ),
    )
    others = (
        θ -> Gamma(2.0, θ), θ -> Weibull(2.0, θ), θ -> Weibull(1.0, θ),
        θ -> Uniform(0.0, 3θ), θ -> truncated(Normal(θ, 1.0); lower = 0.0),
    )
    steps(a) = piecewise_effect(; breaks = [2.0], multipliers = [a, 1.0])
    wrappers = (
        weight, (d, a) -> thin(d, a / 3),
        (d, a) -> thin(d, t -> a / 3 / (1 + t)), (d, a) -> tilt(d, -a / 3),
        modify, (d, a) -> modify(d, a; link = identity),
        (d, a) -> modify(d, -a / 9; link = identity),
        (d, a) -> modify(d, t -> a * t / (1 + t)),
        (d, a) -> modify(d, steps(a)),
        (d, a) -> conditioned_on(d, <(9.0); prob = a / 3),
        (d, a) -> affine(d; scale = a), (d, a) -> thin(modify(d, a), a / 3),
    )
    pairs = (
        Iterators.product(laws, wrappers)...,
        Iterators.product(others, (weight,))...,
    )
    for (law, wrap) in pairs
        for (safe, stock) in ((pdf_ad_safe, pdf), (logpdf_ad_safe, logpdf))
            fitted(v) = safe(wrap(law(v[1]), v[2]), 0.0)
            at(x) = safe(wrap(law(1.5), 1.2), x)
            @test fitted([1.5, 1.2]) ≈ stock(wrap(law(1.5), 1.2), 0.0)
            gradient = ForwardDiff.gradient(fitted, [1.5, 1.2])
            @test all(isfinite, gradient)
            @test isfinite(ForwardDiff.derivative(at, 0.0))
            if pdf_ad_safe(wrap(law(1.5), 1.2), 0.0) == 0
                @test all(iszero, gradient)
            end
        end
    end
    # A density that is not zero moves with the law: this one is `a / 3 / θ`.
    @test ForwardDiff.gradient([1.5, 1.2]) do v
        pdf_ad_safe(thin(Gamma(1.0, v[1]), v[2] / 3), 0.0)
    end ≈ [-1.2 / 3 / 1.5^2, 1 / 3 / 1.5]
    # A point mass at zero stays where it is.
    @test pdf_ad_safe(thin(Dirac(0.0), 0.4), 0.0) == 0.4
    @test pdf_ad_safe(weight(Poisson(2.0), 3.0), 0) == pdf(Poisson(2.0), 0)
end
