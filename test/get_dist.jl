@testitem "get_dist returns the wrapped law, one layer at a time" begin
    using Distributions
    using ConvolvedDistributions: get_dist_recursive

    base = LogNormal(1.5, 0.75)
    inner = affine(base; scale = 3.0)
    for wrap in (
            d -> affine(d; scale = 2.0, shift = 1.0), d -> weight(d, 2.5),
            d -> thin(d, 0.3), cumulative, d -> modify(d, 0.3),
            d -> tilt(d, -0.1), d -> thin(d, t -> exp(-t)),
        )
        for d in (base, inner)
            @test @inferred(get_dist(wrap(d))) === d
            @test @inferred(get_dist_recursive(wrap(d))) === base
        end
    end
    @test get_dist_recursive(thin(weight(base, 1.5), 0.4)) === base

    # A law with nothing to unwrap is returned as it is.
    for d in (Normal(), Poisson(5.0))
        @test @inferred(get_dist(d)) === d
        @test get_dist_recursive(d) === d
    end
    # Unwrapping carries on into a wrapper owned by another package.
    @test get_dist_recursive(thin(truncated(Normal(), -2, 2), 0.5)) == Normal()
end

@testitem "get_dist unwraps each component of a product" begin
    using Distributions
    using ConvolvedDistributions: get_dist_recursive

    base = Normal(2.0, 1.0)
    for product in (
            product_distribution([affine(base; scale = s) for s in (2.0, 3.0)]),
            weight(base, [2.0, 3.0]),
        )
        @test get_dist_recursive(product) == [base, base]
    end
    # A mix of continuous and discrete components.
    mixed = [Normal(), Poisson(2.0)]
    @test collect(get_dist_recursive(product_distribution(weight.(mixed)))) ==
        mixed
    @test collect(get_dist(product_distribution(mixed))) == mixed
end

@testitem "the shared verbs are those of ConvolvedDistributions" begin
    using ConvolvedDistributions

    for name in (:get_dist, :occurrence_probability)
        @test getproperty(ModifiedDistributions, name) ===
            getproperty(ConvolvedDistributions, name)
    end
end
