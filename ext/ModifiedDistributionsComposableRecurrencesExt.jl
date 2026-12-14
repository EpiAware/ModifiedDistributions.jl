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
# `weight` passes those straight through to the inner distribution, and a `thin`
# is a defective law whose cdf is `p` times the inner cdf, so the generic path
# already reads the thin factor wherever the cdf carries it. A leaf with its own
# `delay_masses` (a CensoredDistributions law) is not read through its cdf, so
# the `thin` and `weight` layers over it recurse to the inner masses and apply
# each thin factor once.
#
# - `thin(d, p)`: the masses of `d`, scaled by `p`; nested wrappers recurse, and
#   the kernel sums to `p` times that of `d`.
# - `affine`, `modify`, `weight`: the generic path handles them (a `weight` is
#   a likelihood weight and does not move the masses).
# - `cumulative` and other ops: a cumulative sum or an arbitrary function of a
#   series has no mass meaning, so these throw an informative error.
#
# Function owner: `delay_masses` is owned by ComposableRecurrences; type owner
# is ModifiedDistributions, so extending it for the wrappers is not piracy.
module ModifiedDistributionsComposableRecurrencesExt

using ComposableRecurrences: ComposableRecurrences
using Distributions: Distributions, UnivariateDistribution, Univariate,
    Continuous, Discrete
using ModifiedDistributions: AbstractModifiedDistribution, Affine, Transformed, Weighted,
    ThinOp, get_dist, get_op, get_scale, get_shift, get_factor

# Every op but `thin` lacks a meaning as masses on whole lags, and an affine
# map of a discrete delay by a non-integer scale or shift moves its mass off the
# whole lags, where the pmf sum would silently drop it.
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
function _check_ops(d::Affine{<:Any, <:Any, Discrete})
    isinteger(get_scale(d)) && isinteger(get_shift(d)) || throw(
        ArgumentError(
            "delay_masses of an affine discrete delay needs an integer scale " *
                "and shift, so its mass stays on whole lags; got scale = " *
                "$(get_scale(d)), shift = $(get_shift(d))"
        )
    )
    return _check_ops(get_dist(d))
end
_check_ops(d::AbstractModifiedDistribution) = _check_ops(get_dist(d))
_check_ops(_) = nothing

# The masses of a wrapped delay. A `thin` is a defective law, so its factor
# scales the inner masses (a kernel from a thinned law sums to `p` times the
# inner one) and the recursion applies each thin layer once. `weight` passes the
# cdf family straight through, so it recurses into the inner distribution, which
# honours a leaf's own `delay_masses`. The other wrappers change the density, so
# they take ComposableRecurrences' generic path (`invoke` avoids recursing back
# into the method below); that path reads the wrapper's cdf, which already
# carries any thin layer inside it, so no factor is applied again there.
_masses(d::Weighted, lags, width) = _masses(get_dist(d), lags, width)
function _masses(d::Transformed{<:Any, <:ThinOp}, lags, width)
    return get_factor(get_op(d)) .* _masses(get_dist(d), lags, width)
end
_masses(d::Transformed, lags, width) = _masses(get_dist(d), lags, width)
function _masses(
        d::AbstractModifiedDistribution{Univariate, S}, lags, width
    ) where {S <: Union{Continuous, Discrete}}
    return invoke(
        ComposableRecurrences.delay_masses,
        Tuple{UnivariateDistribution{S}, Any}, d, lags; width
    )
end
# A wrapper that changes the density over a law with another value support
# (such as a CensoredDistributions interval-censored law) has no generic path.
function _masses(d::AbstractModifiedDistribution, lags, width)
    throw(
        ArgumentError(
            "delay_masses of a $(nameof(typeof(d))) over a law with value " *
                "support $(Distributions.value_support(typeof(d))) is only defined " *
                "through `thin`, which passes the inner law's own masses on; " *
                "wrap a continuous or discrete delay instead"
        )
    )
end
function _masses(d, lags, width)
    return ComposableRecurrences.delay_masses(d, lags; width)
end

# One method per support, each more specific than ComposableRecurrences'
# continuous / discrete methods (no ambiguity).
for S in (Continuous, Discrete)
    @eval function ComposableRecurrences.delay_masses(
            d::AbstractModifiedDistribution{Univariate, $S}, lags; width = 1
        )
        _check_ops(d)
        return _masses(d, lags, width)
    end
end

# Any other value support (a law with its own `delay_masses`, e.g. from
# CensoredDistributions): scale the inner masses by the thin factors. The
# continuous and discrete methods above are more specific, so they win there.
function ComposableRecurrences.delay_masses(
        d::AbstractModifiedDistribution{Univariate}, lags; width = 1
    )
    _check_ops(d)
    return _masses(d, lags, width)
end

end # module
