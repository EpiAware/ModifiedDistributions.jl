# ModifiedDistributions × ComposableRecurrences
#
# ComposableRecurrences.jl turns a delay into the masses on whole lags with
# `delay_masses(delay, lags; width)`. A tree from ComposedDistributions compiles
# to a chain of its leaves, and ComposableRecurrences calls `delay_masses` on
# each, so a modified leaf has to supply its own masses.
#
# What needs methods here: the modifier wrappers, all subtypes of
# `AbstractModifiedDistribution`. ComposableRecurrences already turns any
# continuous distribution into masses by double interval censoring it, and any
# discrete one by summing its pmf, reading only `pdf` and the cdf family. A
# `thin` and a `weight` pass those straight through to the inner distribution,
# so that generic path never sees a thin factor. Each wrapper therefore takes
# the generic masses of itself and scales them by the product of every `thin`
# factor in the nest (`_thin_factor`), whatever sits between the factors.
#
# - `thin(d, p)`: the masses of `d`, scaled by `p`; nested wrappers recurse.
# - `affine`, `modify`, `weight`: the generic path handles them (a `weight` is
#   a likelihood weight and does not move the masses).
# - `cumulative` and other ops: a cumulative sum or an arbitrary function of a
#   series has no mass meaning, so these throw an informative error.
#
# Function owner: `delay_masses` is owned by ComposableRecurrences; type owner
# is ModifiedDistributions, so extending it for the wrappers is not piracy.
module ModifiedDistributionsComposableRecurrencesExt

using ComposableRecurrences: ComposableRecurrences
using Distributions: UnivariateDistribution, Univariate, Continuous, Discrete
using ModifiedDistributions: AbstractModifiedDistribution, Transformed, ThinOp,
    get_dist, get_op, _thin_factor

# Every op but `thin` lacks a meaning as masses on whole lags.
function _check_ops(d::Transformed)
    get_op(d) isa ThinOp || throw(
        ArgumentError(
            "delay_masses is undefined for a `Transformed` carrying " *
                "$(nameof(typeof(get_op(d)))): only `thin` has a meaning " *
                "as masses on whole lags, since a cumulative sum or an " *
                "arbitrary function of a series is not a delay"
        )
    )
    return _check_ops(get_dist(d))
end
_check_ops(d::AbstractModifiedDistribution) = _check_ops(get_dist(d))
_check_ops(_) = nothing

# One method per support, each more specific than ComposableRecurrences'
# continuous / discrete methods (no ambiguity). `invoke` reaches those generic
# methods without recursing back into this one.
for S in (Continuous, Discrete)
    @eval function ComposableRecurrences.delay_masses(
            d::AbstractModifiedDistribution{Univariate, $S}, lags; width = 1
        )
        _check_ops(d)
        generic = invoke(
            ComposableRecurrences.delay_masses,
            Tuple{UnivariateDistribution{$S}, Any}, d, lags; width
        )
        return _thin_factor(d) .* generic
    end
end

end # module
