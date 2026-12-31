# Modified (hazard) modifier on both analytic links. The log link
# (proportional hazards) has closed forms throughout, including `quantile`;
# the identity link (additive hazards) has closed-form densities but inverts
# its cdf by monotone bisection, which `quantile` (and `rand`, quantile
# inversion of a uniform draw) exercises here.

SUITE["Modified"] = BenchmarkGroup()
SUITE["Modified"]["LogLink"] = BenchmarkGroup()
SUITE["Modified"]["IdentityLink"] = BenchmarkGroup()
SUITE["Modified"]["Hazard effects"] = BenchmarkGroup()

let
    d = modify(BASE, -log(2.0); link = log)

    SUITE["Modified"]["LogLink"]["construction"] = @benchmarkable modify(
        $BASE, -log(2.0); link = log
    )
    SUITE["Modified"]["LogLink"]["logpdf"] = @benchmarkable logpdf.(
        $d, $TEST_XS
    )
    SUITE["Modified"]["LogLink"]["pdf"] = @benchmarkable pdf.($d, $TEST_XS)
    SUITE["Modified"]["LogLink"]["cdf"] = @benchmarkable cdf.($d, $TEST_XS)
    SUITE["Modified"]["LogLink"]["ccdf"] = @benchmarkable ccdf.($d, $TEST_XS)
    SUITE["Modified"]["LogLink"]["quantile"] = @benchmarkable quantile.(
        $d, $TEST_PS
    )
    SUITE["Modified"]["LogLink"]["rand"] = @benchmarkable rand($d, 100)
end

let
    d = modify(BASE, 0.2; link = identity)

    SUITE["Modified"]["IdentityLink"]["construction"] = @benchmarkable modify(
        $BASE, 0.2; link = identity
    )
    SUITE["Modified"]["IdentityLink"]["logpdf"] = @benchmarkable logpdf.(
        $d, $TEST_XS
    )
    SUITE["Modified"]["IdentityLink"]["pdf"] = @benchmarkable pdf.(
        $d, $TEST_XS
    )
    SUITE["Modified"]["IdentityLink"]["cdf"] = @benchmarkable cdf.(
        $d, $TEST_XS
    )
    SUITE["Modified"]["IdentityLink"]["ccdf"] = @benchmarkable ccdf.(
        $d, $TEST_XS
    )
    SUITE["Modified"]["IdentityLink"]["quantile"] = @benchmarkable quantile.(
        $d, $TEST_PS
    )
    SUITE["Modified"]["IdentityLink"]["rand"] = @benchmarkable rand($d, 100)
end

# A discrete law with an effect for each bin. A vector of points shares one set
# of probabilities.
SUITE["Modified"]["Discrete"] = BenchmarkGroup()

let
    d = modify(NegativeBinomial(5.0, 0.4), fill(0.05, 30))
    days = collect(0.0:29.0)

    SUITE["Modified"]["Discrete"]["logpdf"] = @benchmarkable logpdf($d, 3.0)
    SUITE["Modified"]["Discrete"]["logpdf batch"] = @benchmarkable logpdf(
        $d, $days
    )
    SUITE["Modified"]["Discrete"]["cdf batch"] = @benchmarkable cdf($d, $days)
    SUITE["Modified"]["Discrete"]["rand"] = @benchmarkable rand($d, 100)
end

# A hazard with a break each day, scored at a point in every day.
SUITE["Modified"]["Piecewise"] = BenchmarkGroup()

let
    d = modify(
        Exponential(1.0), piecewise_effect(;
            breaks = collect(1.0:109.0), multipliers = fill(0.02, 110)
        )
    )
    days = collect(0.5:109.5)

    SUITE["Modified"]["Piecewise"]["logpdf batch"] = @benchmarkable logpdf(
        $d, $days
    )
    SUITE["Modified"]["Piecewise"]["cdf batch"] = @benchmarkable cdf($d, $days)
    # The mass left after each day, as the score of a delay to a whole day asks.
    left(d, days) = sum(x -> occurrence_probability(d) - cdf(d, x), days)
    SUITE["Modified"]["Piecewise"]["mass left"] = @benchmarkable $left(
        $d, $days
    )
    SUITE["Modified"]["Piecewise"]["mean"] = @benchmarkable mean($d)
    weighted, records = weight(d), (values = days, weights = fill(2.0, 110))
    SUITE["Modified"]["Piecewise"]["weighted loglikelihood"] =
        @benchmarkable loglikelihood($weighted, $records)
end

# The probability of each day, one call at a time, as ConvolvedDistributions
# works it out. The gradients are in the `AD gradients` group.
let
    d = modify(
        Exponential(1.0), piecewise_effect(;
            breaks = collect(1.0:54.0),
            multipliers = [0.01 + 0.01 * sin(t / 8) for t in 1:55]
        )
    )
    days = collect(1.0:55.0)
    for (name, f) in (("mass", mass), ("logmass", logmass))
        each_day(d, days) = sum(x -> f(d, x - 1, x), days)
        SUITE["Modified"]["Piecewise"]["daily $name"] =
            @benchmarkable $each_day($d, $days)
    end
end

let
    pmf = fill(1 / 15, 15)
    effects = [0.1 * sin(d + t) for d in 1:15, t in 1:60]
    SUITE["Modified"]["Hazard effects"]["matrix"] =
        @benchmarkable ModifiedDistributions.apply_hazard_effects(
        $pmf, $effects
    )
end

# Hazards that are integrated, or searched for where they are cut off, once for
# a whole batch.
SUITE["Modified"]["Numeric"] = BenchmarkGroup()

let
    xs = collect(range(0.1, 12.0; length = 100))
    for (name, effect) in (
            ("function", t -> -0.2 * exp(-t)), ("negative", -0.2),
        )
        d = modify(Gamma(2.0, 1.5), effect; link = identity)
        SUITE["Modified"]["Numeric"]["$name logpdf"] =
            @benchmarkable logpdf($d, 3.0)
        SUITE["Modified"]["Numeric"]["$name logpdf batch"] =
            @benchmarkable logpdf($d, $xs)
    end
end
