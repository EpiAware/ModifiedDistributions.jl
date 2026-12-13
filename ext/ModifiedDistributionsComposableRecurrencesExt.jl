# ModifiedDistributions × ComposableRecurrences
#
# ComposableRecurrences.jl turns a delay into the masses on whole lags with
# `delay_masses(delay, lags; width)`. A tree from ComposedDistributions compiles
# to a chain of its leaves, and ComposableRecurrences calls `delay_masses` on
# each, so a modified leaf has to supply its own masses.
#
# What needs methods here: the four wrappers (`Affine`, `Weighted`,
# `Modified`, `Transformed`). ComposableRecurrences already turns any
# continuous distribution into masses by double interval censoring it, and any
# discrete one by summing its pmf. Applied to a wrapper that treats `thin` as
# part of the density, that generic path loses the thin factor, because a
# `thin` leaves the cdf unchanged and only scales the expected count.
# So each wrapper peels every `thin` factor off the nest (`_thin_factor`),
# takes the masses of what remains through ComposableRecurrences' own generic
# path, and scales them by the product of the factors.
#
# - `thin(d, p)`: the masses of `d`, scaled by `p`; nested wrappers recurse.
# - `affine`, `modify`, `weight`: the generic path handles them once the
#   `thin` factors are peeled (a `weight` is a likelihood weight and does not
#   move the masses).
# - `cumulative` and other ops: a cumulative sum or an arbitrary function of a
#   series has no mass meaning, so these throw an informative error.
#
# Function owner: `delay_masses` is owned by ComposableRecurrences; type owner
# is ModifiedDistributions, so extending it for the wrappers is not piracy.
module ModifiedDistributionsComposableRecurrencesExt

using ComposableRecurrences: ComposableRecurrences
using Distributions: ContinuousUnivariateDistribution,
    DiscreteUnivariateDistribution, Continuous, Discrete
using ModifiedDistributions: Affine, Weighted, Modified, Transformed, ThinOp,
    get_dist, get_scale, get_shift, get_weight, get_effect, get_link, get_op,
    weight, _thin_factor

# --- Peel `thin` factors off a nest of wrappers ------------------------------

_strip_thin(d::Transformed{<:Any, <:ThinOp}) = _strip_thin(get_dist(d))
function _strip_thin(d::Transformed)
    throw(
        ArgumentError(
            "delay_masses is undefined for a `Transformed` carrying " *
                "$(nameof(typeof(get_op(d)))): only `thin` has a meaning " *
                "as masses on whole lags, since a cumulative sum or an " *
                "arbitrary function of a series is not a delay"
        )
    )
end
function _strip_thin(d::Affine)
    return Affine(_strip_thin(get_dist(d)), get_scale(d), get_shift(d))
end
_strip_thin(d::Weighted) = weight(_strip_thin(get_dist(d)), get_weight(d))
function _strip_thin(d::Modified)
    return Modified(_strip_thin(get_dist(d)), get_effect(d), get_link(d))
end
_strip_thin(d) = d

# --- Masses ------------------------------------------------------------------

# ComposableRecurrences' own generic path for the remaining distribution, by
# support: double interval censoring for a continuous one, the pmf summed over
# a lag for a discrete one. `invoke` reaches those methods without recursing
# back into the wrapper methods below.
function _masses(d::ContinuousUnivariateDistribution, lags, width)
    return invoke(
        ComposableRecurrences.delay_masses,
        Tuple{ContinuousUnivariateDistribution, Any}, d, lags; width
    )
end
function _masses(d::DiscreteUnivariateDistribution, lags, width)
    return invoke(
        ComposableRecurrences.delay_masses,
        Tuple{DiscreteUnivariateDistribution, Any}, d, lags; width
    )
end

function _wrapper_masses(d, lags, width)
    factor = _thin_factor(d)
    return factor .* _masses(_strip_thin(d), lags, width)
end

# One method per wrapper and support, so each is more specific than
# ComposableRecurrences' continuous / discrete methods (no ambiguity).
for S in (Continuous, Discrete)
    @eval begin
        function ComposableRecurrences.delay_masses(
                d::Affine{<:Any, <:Any, $S}, lags; width = 1
            )
            return _wrapper_masses(d, lags, width)
        end
        function ComposableRecurrences.delay_masses(
                d::Weighted{<:Any, <:Any, $S}, lags; width = 1
            )
            return _wrapper_masses(d, lags, width)
        end
        function ComposableRecurrences.delay_masses(
                d::Modified{<:Any, <:Any, <:Any, $S}, lags; width = 1
            )
            return _wrapper_masses(d, lags, width)
        end
        function ComposableRecurrences.delay_masses(
                d::Transformed{<:Any, <:Any, $S}, lags; width = 1
            )
            return _wrapper_masses(d, lags, width)
        end
    end
end

end # module
