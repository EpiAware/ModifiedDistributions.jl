# A modifier pipeline

## Introduction

Each modifier in this package wraps one distribution and changes one thing about it. This tutorial takes a delay through the main ones in turn, then stacks them.

### What are we going to do in this exercise
1. Rescale and shift a delay with [`affine`](/lib/public#ModifiedDistributions.affine).

2. Keep only the share of events that are seen with [`thin`](/lib/public#ModifiedDistributions.thin).

3. Change a hazard with [`modify`](/lib/public#ModifiedDistributions.modify).

4. Slow the reports of a daily delay at the weekend with [`apply_hazard_effects`](/lib/public#ModifiedDistributions.apply_hazard_effects).

5. Stack modifiers, and get the original delay back.

### What might I need to know before starting

This tutorial builds on the [Getting started](/tutorials/index#getting-started) overview.

## Packages used

CairoMakie and AlgebraOfGraphics are used for plotting only.

```julia
using ModifiedDistributions, Distributions
using CairoMakie, AlgebraOfGraphics

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)
```

Each figure below draws one function for several distributions.

```julia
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
```

## Rescale and shift a delay

[`affine`](/lib/public#ModifiedDistributions.affine) gives the distribution of `scale * X + shift`. Here a delay becomes twice as long, with a fixed extra day.

```julia
delay = LogNormal(1.5, 0.5)
longer = affine(delay; scale = 2.0, shift = 1.0)

ts = collect(range(0.0, 30.0; length = 300))
compare(
    pdf, ["original" => delay, "twice as long, plus a day" => longer], ts;
    ylabel = "Probability density"
)
```

![](mdokaai.png){width=600px height=350px}

## Keep the events that are seen

With [`thin`](/lib/public#ModifiedDistributions.thin) the event is seen with probability `p`, so the cumulative probability levels off at `p`.

```julia
seen = thin(delay, 0.3)

compare(
    cdf, ["all events" => delay, "30% seen" => seen],
    collect(range(0.0, 20.0; length = 300));
    ylabel = "Cumulative probability"
)
```

![](gapvtnr.png){width=600px height=350px}

A draw is `missing` when the event is not seen.

```julia
using Random
rand(Xoshiro(1), seen, 5)
```

```ansi
5-element Vector{Union{Missing, Float64}}:
  5.845887232931703
   missing
   missing
   missing
 10.7506567557333
```

To count a record several times and leave its distribution unchanged, use [`weight`](/lib/public#ModifiedDistributions.weight) instead.

## Change the hazard

[`modify`](/lib/public#ModifiedDistributions.modify) changes the hazard, the rate at which the event happens among those still waiting. By default it multiplies the hazard by `exp(effect)`, so an effect of `log(0.5)` halves it. A higher hazard brings the event forward, and a lower one delays it.

```julia
admission = Weibull(1.5, 2.0)

ts = collect(range(0.0, 6.0; length = 300))
compare(
    ccdf,
    [
        "original" => admission,
        "hazard doubled" => modify(admission, log(2.0)),
        "hazard halved" => modify(admission, log(0.5)),
    ], ts;
    ylabel = "Probability still waiting"
)
```

![](hrgjzol.png){width=600px height=350px}

With `link = identity` the effect is added to the hazard, such as a second reason for the event that acts at a constant rate.

```julia
compare(
    ccdf,
    [
        "original" => admission,
        "extra hazard of 0.4 a day" => modify(admission, 0.4; link = identity),
    ], ts;
    ylabel = "Probability still waiting"
)
```

![](dtsrofm.png){width=600px height=350px}

## Slow reports at the weekend

Reports are often counted by day, and fewer arrive at a weekend. `apply_hazard_effects` takes the probability of each delay in days and one effect for each day. It adds the effects to the hazard on the logit scale, so every hazard stays between 0 and 1.

Here a case is recorded on a Thursday, so days 2 and 3 are the first weekend.

```julia
using ModifiedDistributions: apply_hazard_effects

days = 0:14
baseline = pdf.(NegativeBinomial(6.0, 0.6), days)
baseline = baseline ./ sum(baseline)

is_weekend = [mod(day, 7) in (2, 3) for day in days]
with_weekends = apply_hazard_effects(baseline, -2.0 .* is_weekend)

reports = (
    day = repeat(days, 2),
    probability = [baseline; with_weekends],
    delay = repeat(["baseline", "fewer at weekends"]; inner = length(days)),
)
draw(
    data(reports) *
        mapping(
        :day => "Delay (days)", :probability => "Probability of a report",
        color = :delay => "Delay", dodge = :delay
    ) *
        visual(BarPlot);
    figure = (size = (600, 350),)
)
```

![](ifhiaoh.png){width=600px height=350px}

The reports that a weekend holds back arrive in the days after it.

## Stack modifiers

A modified distribution is a distribution, so it can be modified again. Here an intervention halves the hazard, reports arrive half a day later and 60% of events are seen.

```julia
halved = modify(admission, log(0.5))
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
```

![](vatnzll.png){width=600px height=350px}

`get_dist` takes off one layer, and `get_dist_recursive` takes off all of them.

```julia
using ConvolvedDistributions: get_dist_recursive
get_dist_recursive(pipeline)
```

```ansi
Weibull distribution
Parameters:
  α = 1.5
  θ = 2.0
```

## Summary
- [`affine`](/lib/public#ModifiedDistributions.affine) rescales and shifts a distribution.

- [`thin`](/lib/public#ModifiedDistributions.thin) keeps the share of events that are seen.

- [`modify`](/lib/public#ModifiedDistributions.modify) multiplies the hazard, or adds to it with `link = identity`.

- `apply_hazard_effects` changes the hazard of a daily delay on each day.

- Modifiers stack, and `get_dist_recursive` gives the original distribution back.
