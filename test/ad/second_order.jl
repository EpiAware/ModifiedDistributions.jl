# A reverse backend around ForwardDiff differentiates the plain numbers inside a
# `Dual`, where it does not show in their type.
@testitem "Reverse over ForwardDiff on laws found by an integral" tags = [
    :ad, :enzyme, :enzyme_reverse, :mooncake, :mooncake_reverse,
] begin
    using ADTypes: AutoEnzyme, AutoForwardDiff, AutoMooncake
    using DifferentiationInterface: SecondOrder, hessian
    using Enzyme: Enzyme
    using ForwardDiff: ForwardDiff
    using ModifiedDistributions: modify, thin, tilt
    using ModifiedDistributions.Distributions: LogNormal, cdf, quantile
    using Mooncake: Mooncake

    laws = (
        θ -> tilt(LogNormal(θ[1], 0.5), -θ[2]),
        θ -> thin(LogNormal(θ[1], 0.5), t -> exp(-θ[2] * t)),
        θ -> modify(LogNormal(θ[1], 0.5), t -> θ[2] * t / (1 + t)),
        θ -> modify(LogNormal(θ[1], 0.5), -0.5 * θ[2]; link = identity),
    )
    enzyme = AutoEnzyme(;
        mode = Enzyme.set_runtime_activity(Enzyme.Reverse),
        function_annotation = Enzyme.Const
    )
    θ = [1.0, 0.2, 2.0]
    for law in laws
        by_time(θ) = cdf(law(θ), θ[3])
        by_level(θ) = quantile(law(θ), θ[3] / 5)
        for target in (by_time, by_level), outer in (enzyme, AutoMooncake())
            expected = ForwardDiff.hessian(target, θ)
            backend = SecondOrder(outer, AutoForwardDiff())
            @test hessian(target, backend, θ) ≈ expected rtol = 1.0e-8
        end
    end
end
