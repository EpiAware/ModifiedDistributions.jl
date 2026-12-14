@testsnippet DuckDistFixtures begin
    using Distributions
    using Random

    # Minimal continuous duck leaf matching Uniform(a, b) with NO Distributions
    # supertype, NO Base.eltype, NO Distributions.insupport, NO
    # Distributions.sampler, and NO Distributions.value_support.
    struct _DuckUniform{T <: Real}
        a::T
        b::T
    end

    Distributions.minimum(d::_DuckUniform) = d.a
    Distributions.maximum(d::_DuckUniform) = d.b
    Distributions.params(d::_DuckUniform) = (d.a, d.b)
    function Distributions.pdf(d::_DuckUniform, x::Real)
        return (d.a <= x <= d.b) ? inv(d.b - d.a) : zero(float(x))
    end
    function Distributions.logpdf(d::_DuckUniform, x::Real)
        return (d.a <= x <= d.b) ? -log(d.b - d.a) : oftype(float(x), -Inf)
    end
    function Distributions.cdf(d::_DuckUniform, x::Real)
        x <= d.a && return zero(float(x))
        x >= d.b && return one(float(x))
        return (x - d.a) / (d.b - d.a)
    end
    Distributions.logcdf(d::_DuckUniform, x::Real) = log(cdf(d, x))
    Distributions.ccdf(d::_DuckUniform, x::Real) = 1 - cdf(d, x)
    Distributions.logccdf(d::_DuckUniform, x::Real) = log(ccdf(d, x))
    function Distributions.quantile(d::_DuckUniform, q::Real)
        return d.a + q * (d.b - d.a)
    end
    Base.rand(rng::AbstractRNG, d::_DuckUniform) = d.a + rand(rng) * (d.b - d.a)
    Distributions.mean(d::_DuckUniform) = (d.a + d.b) / 2
    Distributions.var(d::_DuckUniform) = (d.b - d.a)^2 / 12
    Distributions.entropy(d::_DuckUniform) = log(d.b - d.a)

    # Minimal unbounded continuous duck leaf matching Exponential(1 / rate).
    struct _DuckExp{T <: Real}
        rate::T
    end

    Distributions.minimum(::_DuckExp) = 0.0
    Distributions.maximum(::_DuckExp) = Inf
    Distributions.params(d::_DuckExp) = (d.rate,)
    function Distributions.pdf(d::_DuckExp, x::Real)
        return x >= 0 ? d.rate * exp(-d.rate * x) : zero(float(x))
    end
    function Distributions.logpdf(d::_DuckExp, x::Real)
        return x >= 0 ? log(d.rate) - d.rate * x : oftype(float(x), -Inf)
    end
    function Distributions.cdf(d::_DuckExp, x::Real)
        return x <= 0 ? zero(float(x)) : -expm1(-d.rate * x)
    end
    Distributions.logcdf(d::_DuckExp, x::Real) = log(cdf(d, x))
    function Distributions.ccdf(d::_DuckExp, x::Real)
        return x <= 0 ? one(float(x)) : exp(-d.rate * x)
    end
    function Distributions.logccdf(d::_DuckExp, x::Real)
        return x <= 0 ? zero(float(x)) : -d.rate * x
    end
    function Distributions.quantile(d::_DuckExp, q::Real)
        return -log1p(-q) / d.rate
    end
    Base.rand(rng::AbstractRNG, d::_DuckExp) = randexp(rng) / d.rate

    # Minimal discrete duck leaf on 0:n matching DiscreteUniform(0, n), declaring
    # integer draws via Base.eltype only (NO supertype, NO insupport/sampler).
    struct _DuckDiscreteUnif
        n::Int
    end

    Base.eltype(::Type{_DuckDiscreteUnif}) = Int
    Distributions.minimum(::_DuckDiscreteUnif) = 0
    Distributions.maximum(d::_DuckDiscreteUnif) = d.n
    Distributions.params(d::_DuckDiscreteUnif) = (0, d.n)
    function Distributions.pdf(d::_DuckDiscreteUnif, k::Real)
        return (isinteger(k) && 0 <= k <= d.n) ? 1.0 / (d.n + 1) : 0.0
    end
    function Distributions.logpdf(d::_DuckDiscreteUnif, k::Real)
        return (isinteger(k) && 0 <= k <= d.n) ? -log(d.n + 1) : -Inf
    end
    function Distributions.cdf(d::_DuckDiscreteUnif, k::Real)
        k < 0 && return 0.0
        k >= d.n && return 1.0
        return (floor(Int, k) + 1) / (d.n + 1)
    end
    Distributions.logcdf(d::_DuckDiscreteUnif, k::Real) = log(cdf(d, k))
    Distributions.ccdf(d::_DuckDiscreteUnif, k::Real) = 1 - cdf(d, k)
    Distributions.logccdf(d::_DuckDiscreteUnif, k::Real) = log(ccdf(d, k))
    function Base.rand(rng::AbstractRNG, d::_DuckDiscreteUnif)
        return rand(rng, 0:d.n)
    end
    Distributions.entropy(d::_DuckDiscreteUnif) = log(d.n + 1)
end

@testitem "Duck continuous leaf: Affine, Weighted, Transformed, Modified" setup = [
    DuckDistFixtures,
] begin
    using ModifiedDistributions, Distributions, Random, Test
    using ModifiedDistributions.TestUtils: test_modified_interface

    duck = _DuckUniform(1.0, 3.0)
    ref = Uniform(1.0, 3.0)
    @test !(duck isa Distributions.Distribution)

    # Affine
    ad = @inferred affine(duck; scale = 2.0, shift = 0.5)
    ar = affine(ref; scale = 2.0, shift = 0.5)
    @test Distributions.value_support(typeof(ad)) === Continuous
    @test get_dist(ad) === duck
    @test eltype(ad) === Float64
    @test !insupport(ad, 0.0)
    @test insupport(ad, 3.0)
    for y in (3.0, 4.5, 6.0)
        @test logpdf(ad, y) ≈ logpdf(ar, y)
        @test cdf(ad, y) ≈ cdf(ar, y)
        @test ccdf(ad, y) ≈ ccdf(ar, y)
    end
    @test mean(ad) ≈ mean(ar)
    @test var(ad) ≈ var(ar)
    @test entropy(ad) ≈ entropy(ar)
    @test rand(MersenneTwister(1), ad, 5) isa Vector{Float64}

    # Weighted (scalar, zero, missing, nothing, vector, heterogeneity)
    wd = @inferred weight(duck, 2.5)
    wr = weight(ref, 2.5)
    @test logpdf(wd, 2.0) ≈ logpdf(wr, 2.0)
    @test logpdf(wd, [1.5, 2.0, 2.5]) ≈ logpdf(wr, [1.5, 2.0, 2.5])
    @test logpdf(weight(duck, 0.0), 2.0) == -Inf
    @test logpdf(weight(duck), (value = 2.0, weight = 3.0)) ≈ 3.0 * logpdf(ref, 2.0)
    @test logpdf(weight(duck), 2.0) == -Inf
    @test weight(duck, nothing) === duck
    @test eltype(wd) === Float64
    @test rand(MersenneTwister(2), wd, 4) isa Vector{Float64}

    wvec = weight(duck, [1.0, 2.0])
    @test logpdf(wvec, [1.5, 2.5]) ≈ logpdf(weight(ref, [1.0, 2.0]), [1.5, 2.5])
    wmix = weight([duck, _DuckUniform(2.0, 5.0)], [1.0, 3.0])
    @test logpdf(wmix, [1.5, 3.0]) ≈
        logpdf(ref, 1.5) + 3.0 * logpdf(Uniform(2.0, 5.0), 3.0)
    wmiss = weight([duck, _DuckUniform(2.0, 5.0)])
    @test logpdf(wmiss, (values = [1.5, 3.0], weights = [2.0, 0.5])) ≈
        2.0 * logpdf(ref, 1.5) + 0.5 * logpdf(Uniform(2.0, 5.0), 3.0)

    # Transformed (thin, cumulative, series_transform)
    td = @inferred thin(duck, 0.4)
    @test thin(duck, nothing) === duck
    cd = @inferred cumulative(duck)
    sd = @inferred series_transform(duck, s -> 0.5 .* s)
    for d in (cd, sd)
        @test eltype(d) === Float64
        @test logpdf(d, 2.0) ≈ logpdf(ref, 2.0)
        @test cdf(d, 2.0) ≈ cdf(ref, 2.0)
        @test insupport(d, 2.0)
        @test !insupport(d, 5.0)
        @test rand(MersenneTwister(3), d, 4) isa Vector{Float64}
    end
    # thin is defective: the density and cdf scale by the thinning probability,
    # and a draw can be missing.
    @test eltype(td) === Float64
    @test logpdf(td, 2.0) ≈ log(0.4) + logpdf(ref, 2.0)
    @test cdf(td, 2.0) ≈ 0.4 * cdf(ref, 2.0)
    @test insupport(td, 2.0)
    @test !insupport(td, 5.0)
    @test rand(MersenneTwister(3), td, 4) isa Vector{<:Union{Missing, Float64}}

    # Modified (log link and identity link)
    md_log = @inferred modify(duck, 0.3)
    mr_log = modify(ref, 0.3)
    @test md_log isa UnivariateDistribution{Continuous}
    @test eltype(md_log) === Float64
    @test modify(duck, nothing) === duck
    for x in (1.2, 2.0, 2.8)
        @test logpdf(md_log, x) ≈ logpdf(mr_log, x)
        @test cdf(md_log, x) ≈ cdf(mr_log, x)
    end
    @test occurrence_probability(md_log) == 1.0
    @test !is_defective(md_log)
    @test rand(MersenneTwister(4), md_log, 4) isa Vector{Float64}

    md_id = @inferred modify(duck, 0.25; link = identity)
    mr_id = modify(ref, 0.25; link = identity)
    @test logpdf(md_id, 2.0) ≈ logpdf(mr_id, 2.0)
    @test cdf(md_id, 2.0) ≈ cdf(mr_id, 2.0)

    # TestUtils conformance on duck-wrapped leaves
    for (label, m) in (
            ("duck affine", ad), ("duck weight", wd),
            ("duck thin", td), ("duck cumulative", cd), ("duck modify", md_log),
        )
        ts = test_modified_interface(m; name = label, x = 2.5)
        @test ts isa Test.AbstractTestSet
    end
    ts_rt = test_modified_interface(
        td; name = "duck roundtrip", x = 2.0,
        roundtrip = (get_dist, (t, inner) -> thin(inner, 0.4))
    )
    @test ts_rt isa Test.AbstractTestSet
    ts_rt_w = test_modified_interface(
        wd; name = "duck weight roundtrip", x = 2.0,
        roundtrip = (get_dist, (w, inner) -> weight(inner, w.weight))
    )
    @test ts_rt_w isa Test.AbstractTestSet
end

@testitem "Duck continuous leaf: QuadGK numeric Modified path" setup = [
    DuckDistFixtures,
] begin
    using ModifiedDistributions, Distributions, QuadGK

    duck = _DuckUniform(1.0, 3.0)
    ref = Uniform(1.0, 3.0)

    num_duck = modify(duck, t -> 0.1 * t)
    num_ref = modify(ref, t -> 0.1 * t)
    for x in (1.3, 2.0, 2.7)
        @test logccdf(num_duck, x) ≈ logccdf(num_ref, x) rtol = 1.0e-6
        @test logpdf(num_duck, x) ≈ logpdf(num_ref, x) rtol = 1.0e-6
        @test cdf(num_duck, x) ≈ cdf(num_ref, x) rtol = 1.0e-6
    end

    logit_duck = modify(_DuckExp(0.5), 0.4; link = :logit)
    logit_ref = modify(Exponential(2.0), 0.4; link = :logit)
    @test logpdf(logit_duck, 2.0) ≈ logpdf(logit_ref, 2.0) rtol = 1.0e-6
    @test occurrence_probability(logit_duck) ≈ occurrence_probability(logit_ref) rtol = 1.0e-6
end

@testitem "Duck leaf: ForwardDiff gradient through modifiers" setup = [
    DuckDistFixtures,
] begin
    using ModifiedDistributions, Distributions, ForwardDiff

    # Scalar and parametric duck leaves differentiate cleanly through affine,
    # weight, and modify.
    g_affine = ForwardDiff.gradient(
        θ -> logpdf(
            affine(_DuckUniform(θ[1], θ[2]); scale = θ[3], shift = 0.5),
            4.5
        ),
        [1.0, 3.0, 2.0]
    )
    g_affine_ref = ForwardDiff.gradient(
        θ -> logpdf(
            affine(Uniform(θ[1], θ[2]); scale = θ[3], shift = 0.5),
            4.5
        ),
        [1.0, 3.0, 2.0]
    )
    @test g_affine ≈ g_affine_ref

    g_weight = ForwardDiff.gradient(
        w -> logpdf(weight(_DuckUniform(1.0, 3.0), w[1]), 2.0), [2.5]
    )
    @test g_weight ≈ [logpdf(Uniform(1.0, 3.0), 2.0)]

    g_mod = ForwardDiff.gradient(
        β -> logpdf(modify(_DuckExp(0.5), β[1]), 2.0), [0.3]
    )
    g_mod_ref = ForwardDiff.gradient(
        β -> logpdf(modify(Exponential(2.0), β[1]), 2.0), [0.3]
    )
    @test g_mod ≈ g_mod_ref
end

@testitem "Duck discrete leaf: support propagation, Affine, and discrete Modified" setup = [
    DuckDistFixtures,
] begin
    using ModifiedDistributions, Distributions, Random, Test
    using ModifiedDistributions.TestUtils: test_modified_interface

    duck = _DuckDiscreteUnif(4)
    ref = DiscreteUniform(0, 4)
    @test !(duck isa Distributions.Distribution)

    # Discrete value_support flows from Base.eltype(::Type{...}) === Int.
    ad = @inferred affine(duck; scale = 2.0, shift = 1.0)
    @test Distributions.value_support(typeof(ad)) === Discrete
    @test !insupport(ad, 2.0)
    @test insupport(ad, 3.0)
    @test logpdf(ad, 3.0) ≈ logpdf(affine(ref; scale = 2.0, shift = 1.0), 3.0)
    @test logpdf(ad, 2.0) == -Inf
    @test entropy(ad) ≈ entropy(duck)

    wd = @inferred weight(duck, 2.0)
    @test Distributions.value_support(typeof(wd)) === Discrete
    @test eltype(wd) === Int
    @test rand(MersenneTwister(5), wd, 5) isa Vector{Int}
    @test !insupport(wd, 1.5)
    @test insupport(wd, 2)

    td = @inferred thin(duck, 0.5)
    @test Distributions.value_support(typeof(td)) === Discrete
    @test rand(MersenneTwister(6), td, 5) isa Vector{<:Union{Missing, Int}}

    # Discrete per-bin vector hazard path
    eff = [0.2, -0.1, 0.3, 0.0, 0.1]
    md = @inferred modify(duck, eff)
    mr = modify(ref, eff)
    @test md isa UnivariateDistribution{Discrete}
    for k in 0:4
        @test pdf(md, k) ≈ pdf(mr, k)
        @test logpdf(md, k) ≈ logpdf(mr, k)
        @test cdf(md, k) ≈ cdf(mr, k)
    end
    @test occurrence_probability(md) == 1.0
    @test !is_defective(md)

    # Scalar hazard effect on discrete duck is rejected at construction.
    @test_throws ArgumentError modify(duck, 0.2)

    ts = test_modified_interface(md; name = "duck discrete modify", x = 2)
    @test ts isa Test.AbstractTestSet
end

@testitem "Duck-typing rejects Number and AbstractArray base arguments" begin
    using ModifiedDistributions

    for bad in (2.0, 3, [1.0, 2.0])
        @test_throws ArgumentError affine(bad; scale = 2.0)
        @test_throws ArgumentError weight(bad, 2.0)
        @test_throws ArgumentError weight(bad)
        @test_throws ArgumentError thin(bad, 0.5)
        @test_throws ArgumentError cumulative(bad)
        @test_throws ArgumentError series_transform(bad, identity)
        @test_throws ArgumentError modify(bad, 0.5)
    end
    @test_throws ArgumentError weight([1.0, 2.0], [1.0, 1.0])
    @test_throws ArgumentError weight([1.0, 2.0])
end

@testitem "modify rejects base distributions with abstract ValueSupport" begin
    using ModifiedDistributions, Distributions

    struct _AbstractSupportDist <: UnivariateDistribution{ValueSupport} end
    d = _AbstractSupportDist()
    @test Distributions.value_support(typeof(d)) === ValueSupport

    for effect in (0.2, [0.1, 0.2])
        err = try
            modify(d, effect)
            nothing
        catch caught
            caught
        end
        @test err isa ArgumentError
        @test occursin("Continuous", err.msg)
        @test occursin("Discrete", err.msg)
        @test occursin("interval censoring", err.msg)
    end
end
