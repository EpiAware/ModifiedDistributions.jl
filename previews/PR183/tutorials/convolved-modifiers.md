# Convolving modified distributions

## Introduction

The time from infection to report is often the sum of several stages. `convolved`, from [ConvolvedDistributions.jl](https://github.com/EpiAware/ConvolvedDistributions.jl), adds the stages together, and any stage can be a modified distribution.

### What are we going to do in this exercise
1. Add two stages together.

2. Change the hazard of one stage and see the effect on the total.

3. Rescale the total.

4. Let one stage happen only some of the time.

### What might I need to know before starting

This tutorial builds on the [Getting started](/tutorials/index#getting-started) overview and the [A modifier pipeline](/tutorials/modifier-pipeline#modifier-pipeline) tutorial.

## Packages used

CairoMakie and AlgebraOfGraphics are used for plotting only.

```julia
using ModifiedDistributions, ConvolvedDistributions, Distributions
using CairoMakie, AlgebraOfGraphics

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)
```

Each figure below compares cumulative probabilities.

```julia
function compare(dists; ts = collect(range(0.0, 15.0; length = 200)))
    curves = (
        t = repeat(ts, length(dists)),
        value = reduce(vcat, [cdf(last(d), ts) for d in dists]),
        dist = repeat(first.(dists); inner = length(ts)),
    )
    return draw(
        data(curves) *
            mapping(
            :t => "Delay (days)", :value => "Cumulative probability",
            color = :dist => presorted => "Distribution"
        ) *
            visual(Lines, linewidth = 2);
        figure = (size = (600, 350),)
    )
end;
```

## A total delay

Here the stages are infection to onset, and onset to report.

```julia
onset = Gamma(2.0, 1.0)
report = LogNormal(0.5, 0.4)
total = convolved(onset, report)

compare(
    [
        "infection to onset" => onset, "onset to report" => report,
        "infection to report" => total,
    ]
)
```

![](ktdatjy.png){width=600px height=350px}

## Change one stage

[`modify`](/lib/public#ModifiedDistributions.modify) halves the hazard of onset, so onset comes later and so does the report.

```julia
later_onset = convolved(modify(onset, -log(2.0)), report)

compare(["original" => total, "onset hazard halved" => later_onset])
```

![](chdornt.png){width=600px height=350px}

## Rescale the total

[`affine`](/lib/public#ModifiedDistributions.affine) works on the total as it does on any distribution. Here the whole delay takes twice as long.

```julia
compare(["original" => total, "twice as long" => affine(total; scale = 2.0)])
```

![](bsqmebs.png){width=600px height=350px}

## A stage that does not always happen

If only 30% of infections ever have symptoms, [`thin`](/lib/public#ModifiedDistributions.thin) on the first stage carries through to the total. The chance that an infection is ever reported levels off at 30%.

```julia
compare(
    [
        "everyone has symptoms" => total,
        "30% have symptoms" => convolved(thin(onset, 0.3), report),
    ]
)
```

![](lqfvwzy.png){width=600px height=350px}

## Convolving counts over time

To turn a daily series of infections into expected reports, use [ComposableRecurrences.jl](https://github.com/EpiAware/ComposableRecurrences.jl). Its `gain` keyword takes the share that is reported.

## Summary
- `convolved` adds stages together, and any stage can be modified first.

- The total can be modified in turn.

- A thinned stage limits how many events ever reach the end.

- For named steps, see [Modifiers across composed chains](/tutorials/composed-chains#composed-chains).
