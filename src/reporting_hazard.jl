# ============================================================================
# Discrete-time reporting hazard: PMF <-> hazard and per-bin effects
# ============================================================================
#
# Vector helpers for the epinowcast discrete-time reporting hazard: PMF ->
# hazard, a link-scale modification of the hazard by additive per-bin effects,
# and hazard -> PMF. Every step is AD-safe arithmetic over vectors. These are
# the building blocks the discrete [`Modified`](@ref) path (a per-bin effect
# vector on a discrete base) reuses.

@doc raw"

Discrete-time reporting hazard of a delay PMF.

`delay_hazard(pmf)` converts a delay probability-mass vector `pmf` (the
probability of report at each delay ``d = 0, 1, \dots, D``) to the discrete-time
hazard vector ``h``,

```math
h_d = \frac{p_d}{1 - \sum_{d' < d} p_{d'}},
```

the conditional probability of report at delay ``d`` given no report by delay
``d - 1``. The final hazard is clamped to one (``h_D = 1``) so a PMF that does
not sum to one over the truncated grid is treated as fully reported by the
maximum delay.

The last hazard is always one, so its logit is infinite and
`logit.(delay_hazard(pmf))` has a `NaN` gradient.
To add effects on the logit scale use [`apply_hazard_effects`](@ref), or leave
the last hazard out.

The reduction is a cumulative sum and a divide, seeded from the input element
type, so `Dual`/tracked numbers propagate and the hazard differentiates under
AD.

# Arguments
- `pmf`: the delay PMF over the grid `0:D`.

# Examples
```jldoctest
using ModifiedDistributions

pmf = [0.2, 0.3, 0.3, 0.2]
round.(ModifiedDistributions.delay_hazard(pmf); digits = 4)

# output

4-element Vector{Float64}:
 0.2
 0.375
 0.6
 1.0
```

# See also
- [`hazard_to_pmf`](@ref): the inverse map (hazard -> PMF).
- [`apply_hazard_effects`](@ref): add logit-scale per-bin effects.
"
function delay_hazard(pmf::AbstractVector)
    return _replayed(_plain_delay_hazard, _NoLaw(), _of_one_type(pmf))
end

# Stands in for the law of `_replayed` where there are only numbers.
struct _NoLaw end
map_params(g::G, ::_NoLaw) where {G} = _NoLaw()

function _plain_delay_hazard(::_NoLaw, pmf::AbstractVector)
    T = eltype(pmf)
    # Mass beyond the grid is not yet reported either, unless it is only the
    # rounding of a PMF that sums to one.
    beyond = one(T) - sum(pmf)
    rounding = length(pmf) * eps(typeof(primal(beyond)))
    return _hazard(pmf, beyond > rounding ? beyond : zero(T))
end

# The hazard of masses with `surv` more after them.
function _hazard(pmf::AbstractVector, surv)
    n = length(pmf)
    T = nonmissingtype(eltype(pmf))
    h = zeros(T, n)
    small = _small(typeof(primal(surv)))
    # The mass not yet reported is summed from the end, because subtracting from
    # one loses the tail to rounding.
    # What is left only grows from the last day back, so it is tiny on the last
    # days or not at all.
    d = n
    @inbounds while d > 0 && !(surv + pmf[d] > small)
        surv += pmf[d]
        h[d] = _tiny_fraction(pmf[d], surv)
        d -= 1
    end
    @inbounds for d in d:-1:1
        surv += pmf[d]
        h[d] = pmf[d] / surv
    end
    # Enforce the maximum-delay constraint h_D = 1: everything not yet reported
    # is reported in the final bin, so the reconstructed PMF sums to one.
    h[n] = one(T)
    return h
end

# The hazards on the scale of a link, without the last one, which is fixed.
function _link_scale(law::_NoLaw, pmf::AbstractVector, g::G) where {G}
    return map(g, view(_plain_delay_hazard(law, pmf), 1:(length(pmf) - 1)))
end

# A derivative of `part / whole` has powers of `whole` in it, which vanish when
# it is below this.
_small(::Type{T}) where {T} = cbrt(floatmin(T))

# For one division. `delay_hazard` works `small` out once for all of its own.
function _fraction(part, whole)
    small = _small(typeof(primal(whole)))
    primal(whole) > small && return part / whole
    return _tiny_fraction(promote(part, whole)...)
end

# `part / whole` for a tiny `whole`. Both are first scaled to an ordinary size,
# by a power of two, so that the value stays the same to the last digit. Next to
# the smallest number there is, the derivative is too large to hold and is left
# out. No mass left gives a saturated hazard rather than `0 / 0`.
@noinline function _tiny_fraction(part::T, whole::T) where {T}
    size = primal(whole)
    size > 0 || return one(T)
    size < 2^20 * floatmin(typeof(size)) &&
        return convert(T, primal(part) / size)
    return _scaled_fraction(part, whole)
end
# Kept apart from the division above. Julia can compile the two as one, and
# Enzyme then takes the derivative of the one that is not scaled.
@noinline function _scaled_fraction(part, whole)
    scale = _to_ordinary(primal(whole))
    return (part * scale) / (whole * scale)
end
# Works on a plain value, and marked inactive.
function _to_ordinary(size::T) where {T}
    return ldexp(one(T), min(-exponent(size), exponent(floatmax(T))))
end

@doc raw"

Delay PMF reconstructed from a discrete-time hazard.

`hazard_to_pmf(h)` is the inverse of [`delay_hazard`](@ref): given a hazard
vector ``h`` over delays ``0, 1, \dots, D`` it returns the report-probability
PMF,

```math
p_0 = h_0, \qquad p_d = \left(1 - \sum_{d' < d} p_{d'}\right) h_d.
```

With ``h_D = 1`` the returned PMF sums to one. The reduction carries a running
survival term, seeded from the input element type, so `Dual`/tracked hazards
propagate under AD.

# Arguments
- `h`: the discrete-time hazard over the grid `0:D`, each entry in ``[0, 1]``.

# Examples
```jldoctest
using ModifiedDistributions

pmf = [0.2, 0.3, 0.3, 0.2]
h = ModifiedDistributions.delay_hazard(pmf)
round.(ModifiedDistributions.hazard_to_pmf(h); digits = 4)

# output

4-element Vector{Float64}:
 0.2
 0.3
 0.3
 0.2
```

# See also
- [`delay_hazard`](@ref): the forward map (PMF -> hazard).
- [`apply_hazard_effects`](@ref): add logit-scale per-bin effects.
"
function hazard_to_pmf(hazard::AbstractVector)
    h = _of_one_type(hazard)
    n = length(h)
    T = eltype(h)
    p = zeros(T, n)
    surv = one(T)
    @inbounds for d in 1:n
        p[d] = surv * h[d]
        surv *= one(T) - h[d]
    end
    return p
end

@doc raw"

Modify a delay through its discrete-time hazard, with an effect on each delay.

`apply_hazard_effects(pmf, effects)` adds `effects` to the hazard of the delay
on the logit scale and works out the probabilities again,

```math
\operatorname{logit}(h^{*}_d) = \operatorname{logit}(h_d) + \eta_d,
```

the epinowcast logit-hazard model.
A positive effect brings reports forward to that delay, and a negative one puts
them off to later ones.
Whatever is still to be reported by the last delay is reported on it, so the
last effect changes nothing.
An effect of `-Inf` closes a day, and its reports spread over the later days in
the usual proportions.
Holding them until the next open day is another model, which this is not.
A day with a chance of exactly zero is taken as fixed: its result is zero, and
so is the gradient of that result.

`pmf` can sum to less than one, when some events are never reported.
The effects then act on the events that are, and the result keeps the sum: they
move reports in time and never change how many there are.
A delay cut at a longest day also sums to less than one, and loses its tail
unless you put it on the last day first:

```julia
pmf[end] += 1 - sum(pmf)
```

A sum of zero or above one is an `ArgumentError`.
Apply a share that can be zero to the result instead, because the masses no
longer say what the delay was.

With a matrix of effects, each column is a date and gives a column of the
result.
`pmf` is then one delay for all the dates, or a matrix with a delay in each
column, such as the result of an earlier call.
Effects by delay, place and date, or with more dimensions still, work the same
way, and the result has their shape.
`pmf` is then one delay for all, or an array of that shape.

# Arguments
- `pmf`: the probabilities of the delays `0:D`, or an array of the shape of
  `effects`.
- `effects`: the additive logit-hazard effects ``\eta_d``, one for each delay,
  or an array whose first dimension is the delay. Use zeros for no modification.

# Examples
```jldoctest
using ModifiedDistributions

pmf = [0.2, 0.3, 0.3, 0.2]
# A positive early-delay effect speeds reporting at short delays.
effects = [0.8, 0.4, 0.0, 0.0]
round.(ModifiedDistributions.apply_hazard_effects(pmf, effects); digits = 4)

# output

4-element Vector{Float64}:
 0.3575
 0.3035
 0.2034
 0.1356
```

A second date has no effects, so it keeps the baseline.

```jldoctest
using ModifiedDistributions

pmf = [0.2, 0.3, 0.3, 0.2]
effects = [0.8 0.0; 0.4 0.0; 0.0 0.0; 0.0 0.0]
round.(ModifiedDistributions.apply_hazard_effects(pmf, effects); digits = 4)

# output

4×2 Matrix{Float64}:
 0.3575  0.2
 0.3035  0.3
 0.2034  0.3
 0.1356  0.2
```

# See also
- [`apply_date_effects`](@ref): an effect for each date and not each delay.
- [`delay_hazard`](@ref), [`hazard_to_pmf`](@ref): the hazard <-> PMF maps.
"
function apply_hazard_effects(pmf::AbstractVector, effects::AbstractVector)
    pmf, effects = _of_one_type(pmf), _of_one_type(effects)
    _check_effect_count(pmf, length(effects))
    T = float(promote_type(eltype(pmf), eltype(effects)))
    return _add_effects!(Vector{T}(undef, length(pmf)), pmf, effects)
end
function apply_hazard_effects(pmf::AbstractVecOrMat, effects::AbstractMatrix)
    _check_effect_count(pmf, size(effects, 1))
    return _effects_by_date(pmf, effects, size(effects, 2))
end
# Every dimension after the delay is a set of columns.
function apply_hazard_effects(pmf::AbstractArray, effects::AbstractArray)
    pmf isa AbstractVector || size(pmf) == size(effects) || throw(
        DimensionMismatch(
            "an array of delays needs the shape of the effects; got " *
                "$(size(pmf)) and $(size(effects))"
        )
    )
    columns(x) = reshape(x, size(x, 1), prod(Base.tail(size(x))))
    delays = pmf isa AbstractVector ? pmf : columns(pmf)
    out = apply_hazard_effects(delays, columns(effects))
    return reshape(out, size(effects))
end

@doc raw"

Modify a delay through its discrete-time hazard, with an effect on each date.

`apply_date_effects(pmf, effects)` is for an effect of the day on which an event
is reported, such as a weekend, whatever its delay.
An event of date `t` with delay `d` is reported on date `t + d`, so its hazard
gets `effects[t + d]` on the logit scale,

```math
\operatorname{logit}(h^{*}_{t,d}) = \operatorname{logit}(h_{t,d}) + \eta_{t+d}.
```

The result has a column for each date `t`, from 1, and a row for each delay `d`,
from 0.
It is [`apply_hazard_effects`](@ref) with those effects, so each column keeps
the sum of its delay.

# Arguments
- `pmf`: the probabilities of the delays `0:D`, or a matrix with such a vector
  in each column, one for each date.
- `effects`: the effect of each date, from the first event to the last delay of
  the last one, so `n + D` of them for `n` dates.

# Examples
```jldoctest
using ModifiedDistributions

# Three dates with delays of 0 to 2 days, and fewer reports on day 3.
effects = [0.0, 0.0, -1.0, 0.0, 0.0]
round.(
    ModifiedDistributions.apply_date_effects([0.5, 0.3, 0.2], effects);
    digits = 4
)

# output

3×3 Matrix{Float64}:
 0.5  0.5     0.2689
 0.3  0.1778  0.4386
 0.2  0.3222  0.2924
```

# See also
- [`apply_hazard_effects`](@ref): an effect for each delay.
"
function apply_date_effects(pmf::AbstractVecOrMat, effects::AbstractVector)
    delays = size(pmf, 1)
    dates = length(effects) - delays + 1
    dates >= 0 || throw(
        DimensionMismatch(
            "effects must reach the last delay of the last date; got " *
                "$(length(effects)) for $delays delays"
        )
    )
    return _effects_by_date(pmf, effects, dates)
end

function _effects_by_date(pmf, effects, dates)
    pmf, effects = _of_one_type(pmf), _of_one_type(effects)
    pmf isa AbstractMatrix && size(pmf, 2) != dates && throw(
        DimensionMismatch(
            "a matrix of delays needs a column for each date; got " *
                "$(size(pmf, 2)) columns and effects for $dates dates"
        )
    )
    pmf isa AbstractVector && return _hazard_walk(
        _replayed(_logits_and_total, _NoLaw(), pmf), effects, dates
    )
    T = float(promote_type(eltype(pmf), eltype(effects)))
    return _add_effects!(
        Matrix{T}(undef, size(pmf, 1), dates), pmf, effects
    )
end

# One delay for all the dates, worked out once. Enzyme and Mooncake have a rule
# for this in reverse, as recording every step takes them longer than the walk.
@noinline function _hazard_walk(base, effects, dates)
    T = promote_type(eltype(base), float(eltype(effects)))
    out = Matrix{T}(undef, length(base), dates)
    for t in 1:dates
        _add_date_effects!(out, base, effects, t)
    end
    return out
end

# The rule: adds what `dout`, the derivatives by the result `out`, says of
# `base` and of `effects`. Either is `nothing` where it is not wanted. What was
# left at each delay is summed again from the last one.
function _hazard_walk_back!(dbase, deffects, out, dout)
    n = size(out, 1)
    @inbounds for t in axes(out, 2)
        after = out[n, t]
        by_left = dout[n, t]
        for d in (n - 1):-1:1
            here = out[d, t]
            left = here + after
            # With nothing left, no hazard makes a difference.
            h, rest = iszero(left) ? (zero(left), one(left)) :
                (here / left, after / left)
            by_logit = here * rest * (dout[d, t] - by_left)
            dbase === nothing || (dbase[d] += by_logit)
            _add_effect_on!(deffects, by_logit, d, t)
            by_left = h * dout[d, t] + rest * by_left
            after = left
        end
        dbase === nothing || (dbase[n] += by_left)
    end
    return nothing
end
@inline _add_effect_on!(::Nothing, x, d, t) = nothing
Base.@propagate_inbounds _add_effect_on!(to::AbstractMatrix, x, d, t) =
    to[d, t] += x
Base.@propagate_inbounds _add_effect_on!(to::AbstractVector, x, d, t) =
    to[t + d - 1] += x
const _HeldFloat = Union{Float32, Float64}

# One delay with an effect on each of its days.
function _add_effects!(out, pmf::AbstractVector, effects)
    base = _replayed(_logits_and_total, _NoLaw(), pmf)
    return _add_date_effects!(out, base, effects, 1)
end
function _add_effects!(out, pmfs::AbstractMatrix, effects)
    for t in 1:size(out, 2)
        base = _replayed(_logits_and_total, _NoLaw(), pmfs[:, t])
        _add_date_effects!(out, base, effects, t)
    end
    return out
end

# Inlined, as a call for each date slows a gradient by reverse Enzyme.
@inline function _add_date_effects!(out, base, effects, t)
    n = size(out, 1)
    left = base[n]
    for d in 1:(n - 1)
        h = _logistic(base[d] + _effect_on(effects, d, t))
        out[d, t] = left * h
        left *= one(h) - h
    end
    # Everything not yet reported is reported at the last delay.
    out[n, t] = left
    return out
end
@inline _effect_on(effects::AbstractMatrix, d, t) = effects[d, t]
# By date, and by delay where there is a single date.
@inline _effect_on(effects::AbstractVector, d, t) = effects[t + d - 1]

# The logit of each hazard, and in place of the last one, which is fixed, the
# sum of the masses.
function _logits_and_total(::_NoLaw, pmf::AbstractVector)
    n = length(pmf)
    n == 0 && _throw_no_total()
    T = float(eltype(pmf))
    small = _small(typeof(primal(zero(T))))
    out = Vector{T}(undef, n)
    # The mass after each day is summed from the end, because subtracting from
    # the total loses the tail to rounding.
    after = zero(T)
    for d in n:-1:1
        d < n && (out[d] = _log_ratio(convert(T, pmf[d]), after, small))
        after += pmf[d]
    end
    _check_total(primal(after))
    out[n] = after
    return out
end

# `log(part / rest)`, the logit of a hazard. For a hazard of exactly zero or one
# it is a constant so large that no finite effect moves it, and not infinite, as
# adding an infinite effect of the other sign would give a `NaN`.
function _log_ratio(part::T, rest::T, small) where {T}
    size = min(primal(part), primal(rest))
    size <= small || return log(part / rest)
    primal(rest) > 0 || return convert(T, floatmax(typeof(size)))
    primal(part) > 0 || return convert(T, -floatmax(typeof(size)))
    return _small_log(part, small) - _small_log(rest, small)
end

# The log of a number whose reciprocal can be too large to hold; see
# `_tiny_fraction`.
@noinline function _small_log(x::T, small) where {T}
    size = primal(x)
    size > small && return log(x)
    size < 2^20 * floatmin(typeof(size)) && return convert(T, log(size))
    scale = _to_ordinary(size)
    return log(x * scale) - log(scale)
end

# Masses worked out as `Float32` can be this much above one.
const _TOTAL_SLACK = 1.0e-4
function _check_total(total)
    total <= 0 && _throw_no_total()
    total > 1 + _TOTAL_SLACK && _throw_large_total(total)
    return nothing
end
@noinline _throw_no_total() = throw(
    ArgumentError(
        "the probabilities of a delay sum to zero, so there is no delay to " *
            "modify; apply a share that can be zero after the effects"
    )
)
@noinline _throw_large_total(total) = throw(
    ArgumentError("the probabilities of a delay sum to $total, above one")
)

function _check_effect_count(pmf, n)
    size(pmf, 1) == n || throw(
        DimensionMismatch(
            "effects must have one entry per delay; " *
                "got $n for a PMF of length $(size(pmf, 1))"
        )
    )
    return nothing
end

# The discrete `Modified` path: add per-bin `effects` to the hazard on the scale
# of any link, `h*_d = g⁻¹(g(h_d) + effect_d)`, then reconstruct. The final-bin
# hazard is one, so the last bin takes the mass past it and the PMF sums to one.
function _apply_hazard_link(
        pmf::AbstractVector, effects::AbstractVector, link::HazardLink
    )
    hstar = _linked_hazard(pmf, effects, link)
    bin = _impossible_bin(hstar)
    bin === nothing || _throw_impossible_hazard(bin, hstar[bin])
    return hazard_to_pmf(hstar)
end

# The first bin whose hazard is not a probability by more than rounding error. A
# `NaN` is left to show in the result.
function _impossible_bin(hazard)
    slack = 8 * eps(float(real(primal(one(eltype(hazard))))))
    return findfirst(h -> h < -slack || h > 1 + slack, hazard)
end

@noinline function _throw_impossible_hazard(bin, hazard)
    throw(
        DomainError(
            primal(hazard),
            "the effect on bin $bin gives a hazard that is not between 0 and " *
                "1; use the logit link, which keeps it there"
        )
    )
end

function _linked_hazard(
        pmf::AbstractVector, effects::AbstractVector, link::HazardLink
    )
    _check_effect_count(pmf, length(effects))
    base = _replayed(_link_scale, _NoLaw(), pmf, link.g)
    n = length(pmf)
    T = float(promote_type(eltype(base), eltype(effects)))
    hstar = Vector{T}(undef, n)
    @inbounds for d in 1:n
        if d == n
            hstar[d] = one(T)
        else
            hstar[d] = link.invlink(base[d] + effects[d])
        end
    end
    return hstar
end
