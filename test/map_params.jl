@testitem "map_params rebuilds each modifier around new parameters" begin
    using Distributions
    using EpiAwareADTools: map_params

    # Doubling every number, against the same law built from doubled numbers.
    base = Gamma(2.0, 1.0)
    twice = Gamma(4.0, 2.0)
    double(x) = 2x
    pairs = (
        affine(base; scale = 2.0, shift = 1.0) =>
            affine(twice; scale = 4.0, shift = 2.0),
        weight(base, 3.0) => weight(twice, 6.0),
        weight(base) => weight(twice),
        thin(base, 0.3) => thin(twice, 0.6),
        conditioned_on(base, >(1); prob = 0.4) =>
            conditioned_on(twice, >(1); prob = 0.8),
        modify(base, 0.5) => modify(twice, 1.0),
        modify(base, 0.5; link = identity) =>
            modify(twice, 1.0; link = identity),
        thin(affine(base; scale = 2.0), 0.3) =>
            thin(affine(twice; scale = 4.0), 0.6),
    )
    for (d, expected) in pairs
        @test map_params(double, d) == expected
        @test map_params(identity, d) == d
    end

    # Laws that hold what they worked out when they were built keep it.
    breaks, multipliers = [1.0, 3.0], [0.5, 1.5, 0.2]
    stored = (
        tilt(LogNormal(0.5, 0.4), -0.3),
        thin(base, t -> 1 / (1 + t)),
        thin(base, breaks, multipliers ./ 2),
        modify(base, piecewise_effect(; breaks, multipliers)),
        modify(base, sin; link = identity),
    )
    for d in stored
        same = map_params(identity, d)
        @test typeof(same) === typeof(d)
        @test logpdf(same, 1.5) == logpdf(d, 1.5)
        @test cdf(same, 4.0) == cdf(d, 4.0)
    end
    tilted = first(stored)
    @test map_params(double, tilted).logmgf == 2 * tilted.logmgf
end

@testitem "primal_distribution strips every modifier of AD numbers" begin
    using Distributions, ConvolvedDistributions
    using EpiAwareADTools: primal_distribution
    using ForwardDiff: Dual

    base = Gamma(2.0, 1.0)
    breaks, multipliers = [1.0, 3.0], [0.5, 1.5, 0.2]
    laws(dist, x) = (
        affine(dist; scale = 2x, shift = x),
        weight(dist, 3x),
        thin(dist, 0.3x),
        modify(dist, 0.5x),
        modify(dist, piecewise_effect(; breaks, multipliers = multipliers * x)),
        modify(dist, t -> x * sin(t); link = identity),
        tilt(LogNormal(0.5x, 0.4), -0.3x),
        thin(dist, t -> x / (1 + t)),
        thin(dist, breaks, multipliers * x / 2),
        thin(affine(dist; scale = 2x), 0.3x),
    )
    dual = Dual(1.0, 1.0)
    tracked = laws(Gamma(2dual, dual), dual)
    for (d, expected) in zip(tracked, laws(base, 1.0))
        stripped = primal_distribution(d)
        @test logpdf(stripped, 1.5) isa Float64
        @test logpdf(stripped, 1.5) ≈ logpdf(expected, 1.5)
        @test cdf(stripped, 4.0) ≈ cdf(expected, 4.0)
    end

    # A law from another package needs only its own `primal_distribution`.
    summed = modify(convolved(base, LogNormal(0.5, 0.4)), 0.5)
    @test logpdf(primal_distribution(summed), 3.0) == logpdf(summed, 3.0)
end

@testitem "a function is rebuilt around new captured values" begin
    using EpiAwareADTools: map_params
    using ModifiedDistributions: _Opened, _open

    double(x) = 2x
    doubled(f) = ModifiedDistributions._map_own(double, _open(f))
    # Two numbers of one type, a vector beside a number, an index, and a
    # function inside a function.
    function cases(a, b, v, i)
        inner = t -> a * t
        return (
            (t -> a * t - b) => (t -> 2a * t - 2b),
            (t -> v[1] * t - b) => (t -> 2v[1] * t - 2b),
            (t -> v[i] * t) => (t -> 2v[i] * t),
            (t -> inner(t) + b) => (t -> 2a * t + 2b),
        )
    end
    for (f, expected) in cases(0.5, 0.25, [0.5, 0.25], 2)
        @test _open(f) isa _Opened
        @test _open(f)(1.5) == f(1.5)
        @test doubled(f)(1.5) == expected(1.5)
        @test @inferred(doubled(f)(1.5)) isa Float64
    end

    # A type that cannot hold another kind of number stays closed.
    struct Decay <: Function
        rate::Float64
    end
    struct NarrowDecay{T <: AbstractFloat} <: Function
        rate::T
    end
    struct Rates{T} <: Function
        rates::Vector{T}
    end
    function counted()
        calls = 0.0
        return t -> (calls += 1; t)
    end
    for f in (Decay(0.5), NarrowDecay(0.5), Rates([0.5]), counted(), sin)
        @test _open(f) === f
    end
end

# Each order needs a process of its own: a type that was worked out once stays
# known for the rest of the session, and can hide a fault. The laws have
# different bases, so none is helped by another.
@testitem "types do not depend on what a session calls first" begin
    script = raw"""
    using ModifiedDistributions, Distributions
    using ModifiedDistributions: LogLink, get_breaks, get_dist, get_effect,
        get_factor, get_link, get_multipliers, get_op, get_prob, get_rate,
        get_scale, get_shift, get_weight, thin_factors
    function stepped(d, last)
        multipliers = [0.5, 0.8, last]
        effect = piecewise_effect(; breaks = [1.0, 2.0], multipliers)
        return modify(d, effect; link = LogLink)
    end
    function callable(d)
        return modify(d, t -> -0.1 * exp(-t); link = identity)
    end
    laws = Any[
        stepped(Exponential(1.0), 0.3), stepped(Gamma(2.0, 1.0), 0.0),
        stepped(thin(Weibull(2.0, 1.0), 0.4), 0.3),
        stepped(stepped(LogNormal(0.2, 0.5), 0.3), 0.3),
        modify(stepped(Uniform(0.0, 3.0), 0.3), 0.3),
        modify(stepped(Rayleigh(1.0), 0.3), -0.1; link = identity),
        callable(InverseGaussian(1.0, 2.0)), callable(stepped(Chi(2.0), 0.3)),
        thin(Frechet(3.0, 1.0), [1.0, 2.0], [0.2, 0.5, 0.4]),
        affine(stepped(Erlang(2, 1.0), 0.3); scale = 2.0),
        cumulative(thin(stepped(Levy(0.0, 1.0), 0.3), 0.5)),
        weight(stepped(BetaPrime(2.0, 3.0), 0.3), 2.0),
        modify(DiscreteUniform(0, 2), [0.1, 0.2, 0.3]; link = identity),
        conditioned_on(stepped(Kumaraswamy(2.0, 1.0), 0.3), <(0.5); prob = 0.3),
        tilt(Chisq(3.0), -0.2),
    ]
    getters = [
        get_dist, get_breaks, get_effect, get_factor, get_link,
        get_multipliers, get_op, get_prob, get_rate, get_scale, get_shift,
        get_weight, thin_factors, params, minimum, maximum, cumulative, weight,
    ]
    at_point = [cdf, ccdf, logcdf, logccdf, pdf, logpdf, quantile, invlogccdf]
    calls = Any[
        (occurrence_probability,), (is_defective,), (mean,), (var,),
        ((f, Float64) for f in [at_point; thin; weight; tilt])...,
        ((f, Vector{Float64}) for f in (cdf, logpdf, loglikelihood))...,
        ((f,) for f in getters)...,
    ]
    first_call = parse(Int, only(ARGS))
    for law in laws, (f, args...) in [calls[[first_call]]; calls]
        hasmethod(f, Tuple{typeof(law), args...}) || continue
        types = Base.return_types(f, (typeof(law), args...))
        # `Union{}` is a call that always throws, such as a conditioned cdf.
        known(T) = T === Union{} || isconcretetype(T)
        all(known, types) || println(f, " ", args, " ", law)
    end
    """
    julia = `$(Base.julia_cmd()) --startup-file=no`
    project = Base.active_project()
    # The mass held, the mean, `cdf`, `logccdf` and `quantile`.
    for first_call in (1, 3, 5, 8, 11)
        found = read(
            `$julia --project=$project -e $script $first_call`, String
        )
        @test isempty(found)
    end
end
