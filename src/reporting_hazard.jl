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
    return _replayed(_plain_delay_hazard, _NoLaw(), pmf)
end

# Stands in for the law of `_replayed` where there are only numbers.
struct _NoLaw end
map_params(g::G, ::_NoLaw) where {G} = _NoLaw()

function _plain_delay_hazard(::_NoLaw, pmf::AbstractVector)
    n = length(pmf)
    T = eltype(pmf)
    h = zeros(T, n)
    # The mass not yet reported, summed from the end because subtracting from
    # one loses the tail to rounding. Mass beyond the grid counts too, unless it
    # is only the rounding of a PMF that sums to one.
    beyond = one(T) - sum(pmf)
    P = typeof(primal(beyond))
    surv = beyond > n * eps(P) ? beyond : zero(T)
    small = _small(P)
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
function hazard_to_pmf(h::AbstractVector)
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

Modify a delay PMF through its discrete-time hazard with additive logit effects.

`apply_hazard_effects(pmf, effects)` reshapes a baseline delay `pmf` by adding
`effects` to its hazard on the logit scale and reconstructing the PMF,

```math
\operatorname{logit}(h^{*}_d) = \operatorname{logit}(h_d) + \eta_d, \qquad
p^{*} = \operatorname{hazard\_to\_pmf}(h^{*}),
```

the epinowcast logit-hazard model: a positive effect speeds reporting at that
delay and the returned PMF is the modified per-reference-date delay
distribution. The maximum-delay hazard stays one, so ``p^{*}`` sums to one.
A `pmf` that sums to less than one is a delay that runs past the last day, and
that day takes what is left.

A matrix of effects has a column for each reference date and gives a PMF in each
column.
The hazard of `pmf` is then worked out once for all of them.

The map is `logit -> add -> logistic -> reconstruct`, all AD-safe arithmetic, so
`Dual`/tracked `effects` differentiate through.

# Arguments
- `pmf`: the baseline delay PMF over the grid `0:D`.
- `effects`: the additive logit-hazard effects ``\eta_d``, one per delay, same
  length as `pmf`, or a matrix with such a vector in each column. Use zeros for
  no modification.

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

A second reference date has no effects, so it keeps the baseline.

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
- [`delay_hazard`](@ref), [`hazard_to_pmf`](@ref): the hazard <-> PMF maps.
"
function apply_hazard_effects(pmf::AbstractVector, effects::AbstractVector)
    return _apply_hazard_link(pmf, effects, LogitLink)
end
function apply_hazard_effects(pmf::AbstractVector, effects::AbstractMatrix)
    n, dates = size(effects)
    _check_effect_count(pmf, n)
    base = _replayed(_link_scale, _NoLaw(), pmf, LogitLink.g)
    T = promote_type(eltype(base), eltype(effects))
    p = Matrix{T}(undef, n, dates)
    for t in 1:dates
        surv = one(T)
        for d in 1:(n - 1)
            h = LogitLink.invlink(base[d] + effects[d, t])
            p[d, t] = surv * h
            surv *= one(T) - h
        end
        # Everything not yet reported is reported at the maximum delay.
        p[n, t] = surv
    end
    return p
end

function _check_effect_count(pmf, n)
    length(pmf) == n || throw(
        DimensionMismatch(
            "effects must have one entry per delay; " *
                "got $n for a PMF of length $(length(pmf))"
        )
    )
    return nothing
end

# Generic-link version of `apply_hazard_effects`: reshape a baseline PMF by
# adding per-bin `effects` to its discrete-time hazard on the `link`'s scale,
# `h*_d = g⁻¹(g(h_d) + effect_d)`, then reconstruct. `apply_hazard_effects` is
# the logit-link case; the discrete `Modified` path reuses this for any link,
# including a user callable. The final-bin hazard is pinned to one (the
# maximum-delay constraint) so the reconstructed PMF stays normalised.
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
