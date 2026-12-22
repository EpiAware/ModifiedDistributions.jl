@testitem "get_dist fallback for base distributions" begin
    using Distributions
    using ConvolvedDistributions: get_dist_recursive

    # Unwrapped distributions return themselves.
    for d in (
            Normal(0, 1), Exponential(2.0), Gamma(2.0, 3.0),
            LogNormal(1.5, 0.75), Uniform(0, 1), Poisson(5), Binomial(10, 0.3),
        )
        @test get_dist(d) === d
        @test get_dist_recursive(d) === d
    end

    # Type stability of the fallback.
    d = Normal(0, 1)
    @inferred get_dist(d)
    @test typeof(get_dist(d)) === typeof(d)
end

@testitem "get_dist unwraps the modifier wrappers" begin
    using Distributions

    base = LogNormal(1.5, 0.75)

    # Affine
    ad = affine(base; scale = 2.0, shift = 1.0)
    @test get_dist(ad) === base
    @inferred get_dist(ad)

    # Weighted
    wd = weight(base, 2.5)
    @test get_dist(wd) === base
    @inferred get_dist(wd)

    # Transformed (thin / cumulative)
    td = thin(base, 0.3)
    @test get_dist(td) === base
    cd = cumulative(base)
    @test get_dist(cd) === base

    # Extracted distribution keeps its parameters and interface.
    @test params(get_dist(ad)) == params(base)
    @test params(get_dist(wd)) == params(base)
    @test mean(get_dist(ad)) == mean(base)
    @test pdf(get_dist(td), 2.0) == pdf(base, 2.0)
end

@testitem "get_dist returns an unwrapped distribution unchanged" begin
    using Distributions
    using ConvolvedDistributions: get_dist_recursive

    # The generic fallback is EpiAwareADTools': an unwrapped distribution is
    # its own unwrapped distribution. Foreign wrappers are unwrapped by their
    # owners, not here.
    base = Normal(0, 1)
    @test get_dist(base) === base
    @test get_dist_recursive(base) === base

    # The unwrap hands off from a wrapper here to a wrapper owned elsewhere.
    mixed = thin(truncated(base, -2, 2), 0.5)
    @test get_dist_recursive(mixed) == base
end

@testitem "get_dist_recursive with nested modifier wrappers" begin
    using Distributions
    using ConvolvedDistributions: get_dist_recursive

    base = Normal(5, 2)

    # thin{Affine{Normal}}
    wd = thin(affine(base; scale = 2.0, shift = 1.0), 0.5)
    @test get_dist_recursive(wd) === base
    @test get_dist_recursive(wd) isa Normal

    # Affine peels first, then the recursion reaches the base.
    @test get_dist(wd) isa ModifiedDistributions.Affine
    @test get_dist(get_dist(wd)) === base

    # thin{Affine{LogNormal}}
    base_ln = LogNormal(1.0, 0.5)
    nested = thin(affine(base_ln; scale = 1.5), 0.4)
    @test get_dist_recursive(nested) === base_ln

    # Single wrapper matches get_dist.
    single = affine(Gamma(2.0, 3.0); scale = 2.5)
    @test get_dist_recursive(single) === get_dist(single)

    # Weighted{Affine{Normal}}
    wad = weight(affine(base; scale = 2.0, shift = 1.0), 3.0)
    @test get_dist_recursive(wad) === base
    @test get_dist(wad) isa ModifiedDistributions.Affine

    # A weight moves to the outside of a thin.
    nested_w = thin(weight(base_ln, 1.5), 0.4)
    @test get_dist_recursive(nested_w) === base_ln

    # Single weight wrapper matches get_dist.
    single_w = weight(Gamma(2.0, 3.0), 2.5)
    @test get_dist_recursive(single_w) === get_dist(single_w)

    # Repeated calls are consistent.
    @test get_dist_recursive(wd) === get_dist_recursive(wd)
end

@testitem "get_dist_recursive type consistency" begin
    using Distributions
    using ConvolvedDistributions: get_dist_recursive

    base = Normal(0, 1)
    ad = affine(base; scale = 2.0)
    @test typeof(get_dist_recursive(ad)) === typeof(base)

    nested = thin(affine(base; scale = 2.0), 0.5)
    @test typeof(get_dist_recursive(nested)) === typeof(base)

    wd = weight(base, 2.0)
    @test typeof(get_dist_recursive(wd)) === typeof(base)

    nested_w = weight(affine(base; scale = 2.0), 1.5)
    @test typeof(get_dist_recursive(nested_w)) === typeof(base)
end

@testitem "recursive unwrap maps over product components" begin
    using Distributions
    using ConvolvedDistributions: get_dist_recursive

    wds = product_distribution(
        [affine(Normal(2.0, 1.0); scale = s) for s in (2.0, 3.0)]
    )
    unwrapped = get_dist_recursive(wds)
    (components = unwrapped,)
    @test unwrapped isa AbstractVector
    @test all(c -> c isa Normal, unwrapped)

    # The vectorised `weight(dist, weights)` form is a product of `Weighted`
    # components and unwraps the same way.
    wvec = weight(Normal(2.0, 1.0), [2.0, 3.0])
    unwrapped_w = get_dist_recursive(wvec)
    @test unwrapped_w isa AbstractVector
    @test all(c -> c isa Normal, unwrapped_w)
end

@testitem "ConvolvedDistributions generics unwrap this package's wrappers" begin
    using Distributions
    using ConvolvedDistributions

    # Every wrapper extends ConvolvedDistributions' own generics, so the
    # shared names work whichever package they are called through.
    g = Gamma(2.0, 1.0)
    @test ConvolvedDistributions.get_dist(weight(g, 2.0)) === g
    @test ConvolvedDistributions.get_dist(thin(g, 0.5)) === g
    @test ConvolvedDistributions.get_dist(affine(g; scale = 2.0)) === g
    @test ConvolvedDistributions.get_dist(modify(g, 0.3)) === g
    @test ConvolvedDistributions.get_dist_recursive(weight(g, 2.0)) === g
    @test ConvolvedDistributions.get_dist_recursive(thin(g, 0.5)) === g
    @test ConvolvedDistributions.get_dist_recursive(
        weight(thin(affine(g; scale = 2.0), 0.5), 3.0)
    ) === g
    # A mixed-support weighted product (a ProductDistribution, not a Product)
    # unwraps component-wise through ConvolvedDistributions' own methods.
    mixed = product_distribution(weight.([Normal(), Poisson(2.0)]))
    comps = ConvolvedDistributions.get_dist_recursive(mixed)
    @test comps isa AbstractVector
    @test comps[1] isa Normal
    @test comps[2] isa Poisson
    plain = product_distribution([Normal(), Poisson(2.0)])
    @test ConvolvedDistributions.get_dist(plain)[2] isa Poisson
    @test ModifiedDistributions.get_dist === ConvolvedDistributions.get_dist
    @test ModifiedDistributions.occurrence_probability ===
        ConvolvedDistributions.occurrence_probability
    @test ConvolvedDistributions.occurrence_probability(
        modify(LogNormal(1.5, 0.5), -0.2; link = identity)
    ) < 1
end
