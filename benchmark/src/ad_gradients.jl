# Gradient benchmarks for ModifiedDistributions across AD backends.
#
# Scenarios and the backend list are sourced from the `ADFixtures`
# path package at `test/ADFixtures`, which also drives the test suite
# (`test/ad/runtests.jl`) and the developer docs checklist
# (`docs/src/developer/extending.md`). This keeps the AD surfaces in
# lock-step.
#
# Each (scenario, backend) pair is first smoke-tested to make sure the
# gradient is finite before being registered as a `@benchmarkable`, so
# known-broken combinations are silently omitted and the AirspeedVelocity
# suite can run unattended.

using ADTypes
using DifferentiationInterface
using ForwardDiff
using ReverseDiff
using Enzyme
using Mooncake
using ADFixtures
import DifferentiationInterfaceTest as DIT

SUITE["AD gradients"] = BenchmarkGroup()

# Respect `BENCHMARK_GROUP` and `BENCHMARK_AD_BACKEND` before smoke-testing
# backends: otherwise a non-AD cell (e.g. `Baseline`) or a single-backend cell
# compiles and smoke-tests every AD stack (including Enzyme and Mooncake).
const _SELECTED_GROUP = get(ENV, "BENCHMARK_GROUP", "")
const _SELECTED_BACKEND = get(ENV, "BENCHMARK_AD_BACKEND", "")

if isempty(_SELECTED_GROUP) || _SELECTED_GROUP == "AD gradients"
    # `ADFixtures.scenarios()` builds distributions with the current package
    # API. AirspeedVelocity stages these fixtures against both the PR and the
    # `main` baseline; when the baseline predates an API change, scenario
    # construction throws. Skip the AD suite there rather than aborting the
    # whole benchmark run, so the non-AD comparisons still report.
    ad_scenarios = try
        ADFixtures.scenarios()
    catch err
        @warn(
            "Skipping AD gradient benchmarks: " *
                "scenario construction failed",
            err
        )
        DIT.Scenario{:gradient, :out}[]
    end

    ad_backends = [
        entry for entry in ADFixtures.backends() if
            isempty(_SELECTED_BACKEND) || entry.name == _SELECTED_BACKEND
    ]

    for scen in ad_scenarios
        SUITE["AD gradients"][scen.name] = BenchmarkGroup()
        for entry in ad_backends
            grad_ok = try
                g = DifferentiationInterface.gradient(
                    scen.f, entry.backend, scen.x, scen.contexts...
                )
                g isa AbstractVector && all(isfinite, g)
            catch
                false
            end
            grad_ok || continue

            f = scen.f
            backend = entry.backend
            x = scen.x
            contexts = scen.contexts
            SUITE["AD gradients"][scen.name][entry.name] =
                @benchmarkable DifferentiationInterface.gradient(
                $f, $backend, $x, $contexts...
            )
        end
    end
end
