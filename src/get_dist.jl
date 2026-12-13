# The unwrap protocol. `get_dist`, `get_dist_recursive` and
# `occurrence_probability` are generic functions owned by EpiAwareADTools, whose
# fallbacks return the distribution unchanged (or `1.0`); this package adds a
# method for each wrapper it owns, so the same names work across the EpiAware
# packages (and are re-exported from here).

@doc "

Extract the underlying distribution from an affine-transformed distribution.

Returns the inner distribution before the affine transform was applied.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

d = affine(LogNormal(1.5, 0.5); scale = 2.0)
get_dist(d)

# output

LogNormal distribution
Parameters:
  μ = 1.5
  σ = 0.5
```
"
function get_dist(d::Affine)
    return d.dist
end

@doc "

Extract the underlying distribution from a forward-transformed distribution.

Returns the inner distribution before the forward op (`thin`, `cumulative`,
...) was applied.
"
function get_dist(d::Transformed)
    return d.dist
end

@doc "

Extract the underlying distribution from a hazard-modified distribution.

Returns the base distribution before the modification was applied.
"
function get_dist(d::Modified)
    return d.dist
end

@doc "

Recursively extract the underlying distribution from nested wrapper types.

For a modifier wrapper this unwraps one layer with [`get_dist`](@ref) and
recurses; for anything else the generic fallback returns the distribution
unchanged.

# Examples
```jldoctest
using ModifiedDistributions, Distributions

nested = thin(affine(Normal(0, 1); scale = 2.0), 0.5)
get_dist_recursive(nested)

# output

Normal distribution
Parameters:
  μ = 0.0
  σ = 1.0
```
"
function get_dist_recursive(d::AbstractModifiedDistribution)
    return get_dist_recursive(get_dist(d))
end
