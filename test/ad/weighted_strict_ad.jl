@testitem "Strict Enzyme on Product{Weighted} logpdf" tags = [
    :ad, :enzyme, :enzyme_reverse, :enzyme_forward,
] begin
    # Pins the plain-loop product logpdf: scoring a `Product` of `Weighted`
    # laws must differentiate under plain Enzyme (no runtime activity) in
    # both modes and match ForwardDiff, for vector and joint observations.
    using ADTypes: AutoEnzyme, AutoForwardDiff
    using ModifiedDistributions: weight
    using ModifiedDistributions.Distributions: LogNormal, logpdf
    using DifferentiationInterface: gradient, Constant
    using Enzyme: Enzyme
    using ForwardDiff: ForwardDiff

    vector_obs(θ, obs, cts) = logpdf(weight(LogNormal(θ[1], θ[2]), cts), obs)
    function joint_obs(θ, obs, cts)
        d = weight(LogNormal(θ[1], θ[2]), cts)
        return logpdf(d, (values = obs, weights = cts))
    end
    θ = [1.0, 0.75]
    obs = Constant([0.5, 1.2, 2.5, 3.8, 5.1])
    cts = Constant([3.0, 1.0, 4.0, 2.0, 5.0])

    for f in (vector_obs, joint_obs)
        ref = gradient(f, AutoForwardDiff(), θ, obs, cts)
        for mode in (Enzyme.Reverse, Enzyme.Forward)
            g = gradient(f, AutoEnzyme(; mode), θ, obs, cts)
            @test g ≈ ref rtol = 1.0e-8
        end
    end
end
