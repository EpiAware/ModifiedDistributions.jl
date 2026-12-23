# Weighted likelihoods

## Introduction

Data often arrive as counts: each distinct value once, with the number of times it was seen. [`weight`](/lib/public#ModifiedDistributions.weight) scores each value once and multiplies its log density by the count.

### What are we going to do in this exercise
1. Score a table of counts, and find the best fitting mean.

2. Supply a weight with each observation instead.

3. Simulate from a weighted distribution.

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

## Score a table of counts

Here a delay is measured to the nearest day in 45 people.

```julia
days = [2.0, 3.0, 4.0, 5.0, 6.0]
people = [4, 11, 18, 9, 3]

draw(
    data((; days, people)) *
        mapping(:days => "Delay (days)", :people => "People") *
        visual(BarPlot);
    figure = (size = (600, 300),)
)
```

![](adtbgya.png){width=600px height=300px}

A vector of weights gives one weighted distribution for each value, and `logpdf` adds them up.

```julia
loglik(μ) = logpdf(weight(Normal(μ, 1.2), people), days)
```

```ansi
loglik (generic function with 1 method)
```

The log-likelihood is highest close to the average delay.

```julia
μ = collect(range(3.0, 5.0; length = 201))
draw(
    data((; μ, loglik = loglik.(μ))) *
        mapping(:μ => "Mean delay (days)", :loglik => "Log-likelihood") *
        visual(Lines, linewidth = 2);
    figure = (size = (600, 350),)
)
```

![](kolkhtq.png){width=600px height=350px}

```julia
μ[argmax(loglik.(μ))]
```

```ansi
3.91
```

## Supply the weight with the observation

`weight(d)` leaves the weight open, and each observation brings its own.

```julia
logpdf(weight(Normal(4.0, 1.2)), (value = 3.0, weight = 11))
```

```ansi
-15.933305434429347
```

If the distribution has a weight too, the two are multiplied. A weight of zero, or a missing one, gives `-Inf`.

## Simulate

A weight changes only `logpdf`. Draws, quantiles and moments are those of the distribution inside, so a model that uses `weight` can still simulate data.

```julia
using Random
rand(Xoshiro(42), weight(Normal(4.0, 1.2), 25), 5)
```

```ansi
5-element Vector{Float64}:
 4.94602672192515
 2.944169684854721
 2.9514478213484487
 3.120094042678129
 3.1573657614907833
```

## Summary
- `weight(d, counts)` scores a table of counts in one `logpdf` call.

- `weight(d)` takes the weight with each observation, as `(value = x, weight = w)`.

- A weighted distribution still simulates from the distribution inside it.

- To weight the total of a chain of delays, see [Modifiers across composed chains](/tutorials/composed-chains#composed-chains).
