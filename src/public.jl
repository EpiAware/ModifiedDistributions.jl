# Public API declarations for Julia 1.11+.
#
# Policy: the constructor verbs (`affine`, `weight`, `thin`/`cumulative`,
# `series_transform`, `modify`) are exported; the wrapper types and link
# machinery below are public but not exported: they are needed for dispatch and
# documentation, not for construction.

# The abstract modifier supertype, which downstream packages subtype and
# dispatch on.
public AbstractModifiedDistribution

# The wrapper types, public so downstream code can dispatch on them
# (e.g. `get_dist(d::ModifiedDistributions.Affine)` extensions).
public Affine
public Weighted
# `combine_weights` merges constructor and observation weights.
public combine_weights
public Transformed
# The thin factors of a wrapped distribution, outermost first.
public thin_factors
# Name of the i-th of n nested thin factors in a parameter table.
public thin_layer_key
public Modified
public Tilted
public TimeThinned
public ConditionedOn
public PiecewiseProbability
# The hazard-link machinery: `HazardLink` for dispatch, the named link
# constants for explicit `link =` arguments, and `hazard_link` to wrap a
# custom link pair. Qualified access (`ModifiedDistributions.LogLink`) is
# intended; the functions `log`, `identity` and `logit` cover the common cases
# without any qualification.
public HazardLink
public LogLink
public IdentityLink
public LogitLink
public hazard_link

# The piecewise-constant proportional-hazards multiplier effect type,
# public so downstream code can dispatch on it (e.g. read
# `get_effect(d).breaks`/`.multipliers` off a `PiecewiseEffect`-modified
# leaf); constructed through the exported `piecewise_effect`/`gate` verbs.
public PiecewiseEffect
# Whether its multipliers are the shape of a `gate` and not parameters.
public has_fixed_multipliers

# The discrete-time reporting-hazard vector helpers reused by the discrete
# `modify` path (public but not exported): the PMF <-> hazard maps and the
# per-bin logit-effect reshaping.
public delay_hazard
public hazard_to_pmf
public apply_hazard_effects, apply_date_effects

# The modifier-payload accessors (public but not exported, mirroring the
# wrapper types). They expose the modification data each leaf carries so
# downstream code (notably ComposedDistributions' modifier extension) reads
# them instead of struct fields. The `get_` prefix mirrors the exported
# `get_dist`.
public get_scale
public get_shift
public get_weight
public get_effect
public get_link
public get_breaks
public get_multipliers
public with_effect
public shift_effect
public get_op
public get_factor
public get_prob
public get_rate

# Whether a law shares work across a vector of points.
public has_batched_method

# `TestUtils.test_modified_interface(d)` lets a downstream author verify a
# new modifier leaf against the interface contract.
public TestUtils
