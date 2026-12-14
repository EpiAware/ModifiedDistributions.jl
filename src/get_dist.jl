# The unwrap protocol. `get_dist`, `get_dist_recursive` and
# `occurrence_probability` are generic functions owned by
# ConvolvedDistributions; this package adds a `get_dist` method for each
# wrapper it owns, so the same names work across the EpiAware packages
# (`get_dist` and `occurrence_probability` are re-exported from here).
# `get_dist_recursive` is ConvolvedDistributions' fixed-point unwrap over
# `get_dist`; it needs no method here and is imported from there.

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

Extract the underlying distribution from a weighted distribution.

Returns the base distribution before weighting was applied.
"
function get_dist(d::Weighted)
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
