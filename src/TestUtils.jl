# TestUtils: a public interface-conformance harness for modifier leaves.
#
# `ModifiedDistributions.TestUtils.test_modified_interface(d)` runs one
# interface checklist over a modifier leaf, so a downstream author writing a
# new modifier can drop it into their own `@testset` to verify conformance.
# The package itself runs it over the fixture registry in
# `test/interfaces.jl`.
#
# The harness is deliberately dependency-light: it uses `Test` (a stdlib) and
# the package's own public surface. It returns the `@testset` result so a
# caller can assert on it.
#
# The `free_leaf` / `rewrap_leaf` round-trip check needs functions from
# ComposedDistributions, so it is passed in through `roundtrip`.

@doc raw"""
    ModifiedDistributions.TestUtils

Public interface-conformance harness for the modifier leaves.

`TestUtils.test_modified_interface(d)` runs one interface checklist over a
modifier leaf, so a downstream author writing a new
`AbstractModifiedDistribution` subtype can drop it into their own `@testset`
to verify conformance against the package's leaf contract.
`test_modified_interface` is exported from this submodule.

# Examples
```julia
using ModifiedDistributions, Distributions
using ModifiedDistributions.TestUtils: test_modified_interface

test_modified_interface(affine(LogNormal(1.5, 0.5); scale = 2.0); x = 3.0)
```
"""
module TestUtils

using Test: @testset, @test
using Distributions: Distributions, ccdf, cdf, insupport, logccdf, logcdf,
    logpdf, params, quantile

using ..ModifiedDistributions: AbstractModifiedDistribution, get_dist

export test_modified_interface

@doc """

Assert a modified distribution satisfies the `AbstractModifiedDistribution`
contract.

`test_modified_interface(d)` checks `d` subtypes
`AbstractModifiedDistribution` and exposes the leaf-modifier interface:
`get_dist` returns the inner
distribution (not `d` itself), `params` is a `Tuple`, `show` is non-empty,
`logpdf` at the in-support point `x` is a number, and the support holds `x`.
The cdf functions must agree with each other at `x`, and `quantile` must return
`x` from its own cdf. Returns the `@testset` object.

The `free_leaf` / `rewrap_leaf` round-trip is not checked here: those verbs are
ComposedDistributions.jl's generics, and their modifier-leaf methods live in
this package's own `ModifiedDistributionsComposedDistributionsExt`. Pass
`roundtrip = (free_leaf, rewrap_leaf)` to inject the round-trip check
(`rewrap(d, free(d))` must rebuild an equivalent leaf) when a package
providing them is loaded.

# Arguments
- `d`: the modifier leaf to check.

# Keyword Arguments
- `name`: the `@testset` label (defaults to the type name of `d`).
- `x`: an in-support point at which to score `logpdf` (default `1.0`).
- `has_cdf`: whether `d` has a `cdf` and `quantile` to check (default `true`).
- `roundtrip`: `nothing` (default) or a `(free, rewrap)` function pair to
  run the leaf round-trip check.
""" function test_modified_interface end

function test_modified_interface(
        d; name::AbstractString = string(nameof(typeof(d))), x::Real = 1.0,
        has_cdf::Bool = true, roundtrip::Union{Nothing, Tuple} = nothing
    )
    return @testset "modified interface: $name" begin
        @test d isa AbstractModifiedDistribution
        # Inner accessor: the wrapped base, never the wrapper itself.
        inner = get_dist(d)
        @test !(inner isa Number)
        @test !(inner isa AbstractArray)
        @test inner !== d
        # The universal distribution interface.
        @test params(d) isa Tuple
        @test !isempty(sprint(show, d))
        @test !isnan(logpdf(d, x))
        @test insupport(d, x)
        @test minimum(d) <= x <= maximum(d)
        if has_cdf
            p = cdf(d, x)
            @test 0 <= p <= 1
            @test p + ccdf(d, x) ≈ 1
            @test logcdf(d, x) ≈ log(p)
            @test logccdf(d, x) ≈ log(ccdf(d, x))
            @test quantile(d, p) ≈ x rtol = 1.0e-6
        end
        # Injected leaf round-trip (ComposedDistributions-owned verbs).
        if roundtrip !== nothing
            free, rewrap = roundtrip
            leaf = free(d)
            @test !(leaf isa Number)
            @test !(leaf isa AbstractArray)
            rebuilt = rewrap(d, leaf)
            @test rebuilt isa AbstractModifiedDistribution
            @test logpdf(rebuilt, x) ≈ logpdf(d, x)
        end
    end
end

end # module TestUtils
