# Convolving modified distributions

## Introduction

ConvolvedDistributions.jl sums independent delay distributions into a single total-delay distribution (`convolved`). Loading it alongside ModifiedDistributions activates a package extension that lets modified distributions serve as convolution components, including primal quadrature-window reconstruction and AD-safe survival evaluation.

### What are we going to do in this exercise
1. Build a two-stage total delay with `convolved` and check its mean.

2. Modify a stage with [`modify`](/lib/public#ModifiedDistributions.modify) or time-scale the fused total with [`affine`](/lib/public#ModifiedDistributions.affine).

3. See that [`thin`](/lib/public#ModifiedDistributions.thin) on one fused delay makes the fused total defective, scaling its cdf by the thinning probability.

4. Collapse a ComposedDistributions.jl delay chain with modifiers via `observed_distribution`.

5. Note where count-series convolutions (`gain = p`, `cumsum`) live in the ecosystem.

### What might I need to know before starting

This tutorial builds on the [Getting started](/tutorials/index#getting-started) overview, the [A modifier pipeline](/tutorials/modifier-pipeline#modifier-pipeline) tutorial and the [Modifiers across composed chains](/tutorials/composed-chains#composed-chains) tutorial, and uses Distributions.jl, ConvolvedDistributions.jl, ComposedDistributions.jl and ModifiedDistributions.jl, with CairoMakie and AlgebraOfGraphics for the figure.

## Packages used

Loading ConvolvedDistributions and ComposedDistributions activates the two package extensions; CairoMakie and AlgebraOfGraphics are used for plotting only.

```julia
using ModifiedDistributions, ConvolvedDistributions, Distributions
using ComposedDistributions
using CairoMakie, AlgebraOfGraphics

CairoMakie.activate!(type = "png", px_per_unit = 2)
set_theme!(theme_latexfonts(); fontsize = 14)
```

## A convolved total delay

An observed delay is often the sum of independent stages: here infection-to-onset plus onset-to-report. `convolved` fuses the two into one total-delay distribution, and its mean is the sum of the stage means.

```julia
onset = Gamma(2.0, 1.0)
report = LogNormal(0.5, 0.4)
total = convolved(onset, report)
(total_mean = mean(total), stage_sum = mean(onset) + mean(report))
```

```ansi
(total_mean = 3.7860384307500734, stage_sum = 3.7860384307500734)
```

## Modifying a convolution component

[`modify`](/lib/public#ModifiedDistributions.modify) changes a stage's hazard before convolving it with the next stage. Halving the onset-to-report hazard (`β = -log(2.0)`) stretches the onset delay and shifts the convolved total-delay CDF rightward.

```julia
halved_onset = modify(onset, -log(2.0))
total_halved = convolved(halved_onset, report)
xs = collect(range(0.0, 15.0; length = 200))

curves = (
    delay = vcat(xs, xs),
    cdf = vcat(cdf.(total, xs), cdf.(total_halved, xs)),
    model = vcat(
        fill("baseline", length(xs)),
        fill("halved onset hazard", length(xs))
    ),
)
draw(
    data(curves) *
        mapping(
        :delay => "Delay (days)", :cdf => "Cumulative probability",
        color = :model => "Delay model"
    ) *
        visual(Lines, linewidth = 2);
    figure = (size = (600, 350),)
)
```

![](mfrnout.png){width=600px height=350px}

## Time-scaling a convolved delay

[`affine`](/lib/public#ModifiedDistributions.affine) wraps the total delay just as it wraps any univariate distribution, so a change of time unit (or a stretch of the delay) scales the fused total. Doubling the delay doubles its mean and median.

```julia
stretched = affine(total; scale = 2.0)
(
    total_mean = mean(total),
    stretched_mean = mean(stretched),
    cdf_at_6_base = cdf(total, 6.0),
    cdf_at_6_stretched = cdf(stretched, 6.0),
)
```

```ansi
(total_mean = 3.7860384307500734, stretched_mean = 7.572076861500147, cdf_at_6_base = 0.9065216141891149, cdf_at_6_stretched = 0.35674831173470944)
```

## A thinned stage makes the fused total defective

A forward op such as [`cumulative`](/lib/public#ModifiedDistributions.cumulative) carries metadata for downstream count series without altering the delay density. The [`thin`](/lib/public#ModifiedDistributions.thin) modifier does change it: a thinned stage is defective, so when it sits inside `convolved` the fused total is defective too, and its CDF is the unwrapped delay's CDF times the thinning probability.

```julia
fused_plain = convolved(onset, report)
fused_thinned_stage = convolved(thin(onset, 0.3), report)
(
    cdf_plain = cdf(fused_plain, 4.0),
    cdf_with_op_inside = cdf(fused_thinned_stage, 4.0),
)
```

```ansi
(cdf_plain = 0.6238028661157885, cdf_with_op_inside = 0.18714085983473652)
```

## Modified steps inside a composed chain

When a [ComposedDistributions.jl](https://github.com/EpiAware/ComposedDistributions.jl) `Sequential` chain carries modified steps, `observed_distribution` collapses the chain directly to a `Convolved` distribution containing those wrappers.

```julia
chain = sequential(:infect_onset => halved_onset, :onset_report => report)
chain_total = observed_distribution(chain)
(
    chain_cdf_4 = cdf(chain_total, 4.0),
    direct_cdf_4 = cdf(total_halved, 4.0),
)
```

```ansi
(chain_cdf_4 = 0.40317845475886155, direct_cdf_4 = 0.40317845475886155)
```

## Count-series convolutions

Series-level convolution and ascertainment belong to [ComposableRecurrences.jl](https://github.com/EpiAware/ComposableRecurrences.jl) rather than ConvolvedDistributions.jl. Discretise continuous delays explicitly with [CensoredDistributions.jl](https://github.com/EpiAware/CensoredDistributions.jl) (`double_interval_censored` or `interval_censored`), then pass `gain = p` on `Convolution` / `Recurrence` for ascertainment or take `cumsum(Convolution(...)(x))` for cumulative counts.

## Summary
- `convolved` fuses independent stages (including `modify`, `affine`, and `weight` wrappers) into one univariate total-delay distribution.

- [`affine`](/lib/public#ModifiedDistributions.affine) rescales or shifts a fused `Convolved` distribution directly.

- [`thin`](/lib/public#ModifiedDistributions.thin) inside `convolved` makes the fused total defective (its CDF scales by the thinning probability); [`cumulative`](/lib/public#ModifiedDistributions.cumulative) and [`series_transform`](/lib/public#ModifiedDistributions.series_transform) remain transparent.

- `observed_distribution` preserves modifier wrappers across `Sequential` chains.

- For time-series convolutions (`gain = p`, `cumsum(Convolution(...)(x))`), use [ComposableRecurrences.jl](https://github.com/EpiAware/ComposableRecurrences.jl) with [CensoredDistributions.jl](https://github.com/EpiAware/CensoredDistributions.jl).
