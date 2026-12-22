# # [A modifier pipeline](@id modifier-pipeline)
#
# ## Introduction
#
# Each modifier in this package wraps one distribution and changes one thing about it.
# This tutorial takes a delay through the main ones in turn, then stacks them.
#
# ### What are we going to do in this exercise
#
# 1. Rescale and shift a delay with [`affine`](@ref).
# 2. Keep only the share of events that are seen with [`thin`](@ref).
# 3. Change a hazard with [`modify`](@ref).
# 4. Stack modifiers, and get the original delay back.
#
# ### What might I need to know before starting
#
# This tutorial builds on the [Getting started](@ref getting-started) overview.

# ## Packages used
#
# CairoMakie and AlgebraOfGraphics are used for plotting only.

using ModifiedDistributions, Distributions
using CairoMakie, AlgebraOfGraphics

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)

# Each figure below draws one function for several distributions.

function compare(f, dists, ts; ylabel)
    curves = (
        t = repeat(ts, length(dists)),
        value = reduce(vcat, [f.(last(d), ts) for d in dists]),
        dist = repeat(first.(dists); inner = length(ts)),
    )
    return draw(
        data(curves) *
            mapping(
            :t => "Delay (days)", :value => ylabel,
            color = :dist => presorted => "Distribution"
        ) *
            visual(Lines, linewidth = 2);
        figure = (size = (600, 350),)
    )
end;

# ## Rescale and shift a delay
#
# [`affine`](@ref) gives the distribution of `scale * X + shift`.
# Here a delay becomes twice as long, with a fixed extra day.

delay = LogNormal(1.5, 0.5)
longer = affine(delay; scale = 2.0, shift = 1.0)

ts = collect(range(0.0, 30.0; length = 300))
compare(
    pdf, ["original" => delay, "twice as long, plus a day" => longer], ts;
    ylabel = "Probability density"
)

# ## Keep the events that are seen
#
# With [`thin`](@ref) the event is seen with probability `p`, so the cumulative probability levels off at `p`.

seen = thin(delay, 0.3)

compare(
    cdf, ["all events" => delay, "30% seen" => seen],
    collect(range(0.0, 20.0; length = 300));
    ylabel = "Cumulative probability"
)

# A draw is `missing` when the event is not seen.

using Random
rand(Xoshiro(1), seen, 5)

# To count a record several times and leave its distribution unchanged, use [`weight`](@ref) instead.

# ## Change the hazard
#
# [`modify`](@ref) changes the hazard, the rate at which the event happens among those still waiting.
# By default it multiplies the hazard by `exp(effect)`.
# A higher hazard brings the event forward, and a lower one delays it.

admission = Weibull(1.5, 2.0)

ts = collect(range(0.0, 6.0; length = 300))
compare(
    ccdf,
    [
        "original" => admission,
        "hazard doubled" => modify(admission, log(2.0)),
        "hazard halved" => modify(admission, -log(2.0)),
    ], ts;
    ylabel = "Probability still waiting"
)

# With `link = identity` the effect is added to the hazard, such as a second reason for the event that acts at a constant rate.

compare(
    ccdf,
    [
        "original" => admission,
        "extra hazard of 0.4 a day" => modify(admission, 0.4; link = identity),
    ], ts;
    ylabel = "Probability still waiting"
)

# ## Stack modifiers
#
# A modified distribution is a distribution, so it can be modified again.
# Here an intervention halves the hazard, reports arrive half a day later and 60% of events are seen.

halved = modify(admission, -log(2.0))
reported = affine(halved; shift = 0.5)
pipeline = thin(reported, 0.6)

compare(
    cdf,
    [
        "original" => admission,
        "1. hazard halved" => halved,
        "2. reported later" => reported,
        "3. 60% seen" => pipeline,
    ], ts;
    ylabel = "Cumulative probability"
)

# `get_dist` takes off one layer, and `get_dist_recursive` takes off all of them.

using ConvolvedDistributions: get_dist_recursive
get_dist_recursive(pipeline)

# ## Summary
#
# - [`affine`](@ref) rescales and shifts a distribution.
# - [`thin`](@ref) keeps the share of events that are seen.
# - [`modify`](@ref) multiplies the hazard, or adds to it with `link = identity`.
# - Modifiers stack, and `get_dist_recursive` gives the original distribution back.
