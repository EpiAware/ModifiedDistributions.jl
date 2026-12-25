# Modifiers across composed chains

## Introduction

[ComposedDistributions.jl](https://github.com/EpiAware/ComposedDistributions.jl) joins named steps, such as onset to admission and admission to death, into a chain. A modifier applied to a chain changes the total time from its first event to its last.

### What are we going to do in this exercise
1. Build a chain of two steps.

2. Rescale and thin its total delay.

3. Weight an observed total.

4. Modify a single step instead.

### What might I need to know before starting

This tutorial builds on the [Getting started](/tutorials/index#getting-started) overview and the [A modifier pipeline](/tutorials/modifier-pipeline#modifier-pipeline) tutorial.

## Packages used

CairoMakie and AlgebraOfGraphics are used for plotting only.

```julia
using ModifiedDistributions, ComposedDistributions, Distributions
using CairoMakie, AlgebraOfGraphics

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)
```

Each figure below compares cumulative probabilities.

```julia
function compare(dists; ts = collect(range(0.0, 20.0; length = 200)))
    curves = (
        t = repeat(ts, length(dists)),
        value = reduce(vcat, [cdf.(last(d), ts) for d in dists]),
        dist = repeat(first.(dists); inner = length(ts)),
    )
    return draw(
        data(curves) *
            mapping(
            :t => "Onset to death (days)", :value => "Cumulative probability",
            color = :dist => presorted => "Distribution"
        ) *
            visual(Lines, linewidth = 2);
        figure = (size = (600, 350),)
    )
end;
```

## A chain of two steps

```julia
chain = sequential(
    :onset_admit => Gamma(2.0, 1.0),
    :admit_death => LogNormal(0.5, 0.4)
)
```

```ansi
Sequential (2 steps)
├─ onset_admit: Gamma(2.0, 1.0)
└─ admit_death: LogNormal(0.5, 0.4)

```

`observed_distribution` gives the total, from onset to death.

```julia
total = observed_distribution(chain);
```

## Modify the total

[`affine`](/lib/public#ModifiedDistributions.affine) on the chain rescales the total, and [`thin`](/lib/public#ModifiedDistributions.thin) lets only a share of patients reach the end.

```julia
compare(
    [
        "original" => total,
        "twice as long" => affine(chain; scale = 2.0),
        "30% die" => thin(chain, 0.3),
    ]
)
```

![](rqmixme.png){width=600px height=350px}

## Weight an observed total

[`weight`](/lib/public#ModifiedDistributions.weight) counts a record several times. Three patients who each died five days after onset contribute

```julia
logpdf(weight(chain, 3.0), 5.0)
```

```ansi
-5.969634604889458
```

## Modify one step

A step can be modified before it goes into the chain. Here the hazard of admission is halved, which delays the total.

```julia
slower = sequential(
    :onset_admit => modify(Gamma(2.0, 1.0), -log(2.0)),
    :admit_death => LogNormal(0.5, 0.4)
)

compare(
    [
        "original" => total,
        "admission hazard halved" => observed_distribution(slower),
    ]
)
```

![](rtcwzcy.png){width=600px height=350px}

## Summary
- A modifier on a chain changes its total delay.

- A modifier on a step changes that step, and the total follows.

- A modifier on `parallel` branches changes each branch.
