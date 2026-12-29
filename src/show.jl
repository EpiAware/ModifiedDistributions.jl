# A modified distribution prints as the call that builds it, on one line.

# Distributions.jl lists every field in the longer form.
function Base.show(
        io::IO, ::MIME"text/plain", d::AbstractModifiedDistribution
    )
    return show(io, d)
end
# A subtype from another package without a `show` prints as `Name(inner)`.
function Base.show(io::IO, d::AbstractModifiedDistribution)
    return print(io, nameof(typeof(d)), "(", get_dist(d), ")")
end

# A call, without the keyword arguments that hold their default. The values are
# written to `io`, which keeps its limit on the length of a vector.
function _print_call(io, name, args...; kwargs...)
    print(io, name, "(")
    for (i, arg) in enumerate(args)
        i == 1 || print(io, ", ")
        print(io, arg)
    end
    separator = "; "
    for (key, value) in kwargs
        value === nothing && continue
        print(io, separator, key, " = ", value)
        separator = ", "
    end
    return print(io, ")")
end
_unless(default, x) = x == default ? nothing : x

Base.show(io::IO, d::Affine) = _print_call(
    io, "affine", d.dist;
    scale = _unless(1, d.scale), shift = _unless(0, d.shift)
)
Base.show(io::IO, d::Weighted) = ismissing(d.weight) ?
    _print_call(io, "weight", d.dist) :
    _print_call(io, "weight", d.dist, d.weight)
Base.show(io::IO, d::Transformed) =
    _print_call(io, "series_transform", d.dist, d.op)
Base.show(io::IO, d::Transformed{<:Any, <:ThinOp}) =
    _print_call(io, "thin", d.dist, d.op.factor)
Base.show(io::IO, d::Transformed{<:Any, CumulativeOp}) =
    _print_call(io, "cumulative", d.dist)
Base.show(io::IO, d::Tilted) = _print_call(io, "tilt", d.dist, d.rate)
Base.show(io::IO, d::TimeThinned) = _print_call(io, "thin", d.dist, d.prob)
Base.show(io::IO, d::_PiecewiseThinned) = _print_call(
    io, "thin", d.dist, d.prob.breaks, d.prob.probabilities
)
Base.show(io::IO, d::ConditionedOn) = _print_call(
    io, "conditioned_on", d.dist, d.pred;
    prob = d.prob, max_tries = _unless(1000, d.max_tries)
)
function Base.show(io::IO, d::Modified)
    if _is_gate(d.effect)
        return _print_call(io, "gate", d.dist, d.effect.breaks...)
    end
    link = d.link === LogLink ? nothing : d.link
    return _print_call(io, "modify", d.dist, d.effect; link)
end

_is_gate(effect) = false
_is_gate(effect::PiecewiseEffect) =
    has_fixed_multipliers(effect) && effect.multipliers == [0, 1, 0]

Base.show(io::IO, h::_Held) = show(io, h.values)
Base.show(io::IO, e::PiecewiseEffect) = _print_call(
    io, "piecewise_effect"; breaks = e.breaks, multipliers = e.multipliers
)
Base.show(io::IO, p::PiecewiseProbability) =
    _print_call(io, "PiecewiseProbability", p.breaks, p.probabilities)

# The named links print as the `link` argument that gives them.
function Base.show(io::IO, l::HazardLink)
    l === LogLink && return print(io, "log")
    l === IdentityLink && return print(io, "identity")
    l === LogitLink && return print(io, "logit")
    return _print_call(io, "hazard_link", l.g, l.invlink)
end
