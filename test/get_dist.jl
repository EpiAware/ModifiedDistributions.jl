@testitem "get_dist returns the wrapped law, one layer at a time" begin
    using Distributions
    using ConvolvedDistributions: get_dist_recursive

    base = LogNormal(1.5, 0.75)
    for wrapped in (
            affine(base; scale = 2.0, shift = 1.0), weight(base, 2.5),
            thin(base, 0.3), cumulative(base), modify(base, 0.3),
        )
        @test @inferred(get_dist(wrapped)) === base
        @test @inferred(get_dist_recursive(wrapped)) === base
    end

    inner = affine(base; scale = 2.0, shift = 1.0)
    for nested in (thin(inner, 0.5), weight(inner, 3.0))
        @test get_dist(nested) === inner
        @test @inferred(get_dist_recursive(nested)) === base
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
