# Rebuilding each wrapper around new parameters, for `map_params` of
# EpiAwareADTools. `primal_distribution` follows from it, and so does replaying
# a call on a compiled ReverseDiff tape.
#
# What a wrapper worked out when it was built, such as a normaliser, is a
# parameter of its own here and is not worked out again.

function map_params(g::G, d::Affine) where {G}
    dist = _map_inner(g, d.dist)
    return Affine(dist, promote(g(d.scale), g(d.shift))...)
end
function map_params(g::G, d::Weighted) where {G}
    return Weighted(_map_inner(g, d.dist), _map_own(g, d.weight))
end
function map_params(g::G, d::Transformed) where {G}
    return Transformed(_map_inner(g, d.dist), _map_own(g, d.op))
end
function map_params(g::G, d::ConditionedOn) where {G}
    dist = _map_inner(g, d.dist)
    return ConditionedOn(dist, d.pred, _map_own(g, d.prob), d.max_tries)
end
function map_params(g::G, d::Modified) where {G}
    dist = _map_inner(g, d.dist)
    effect = _map_own(g, d.effect)
    return Modified(dist, effect, d.link, _map_own(g, d.starts))
end
function map_params(g::G, d::Tilted) where {G}
    return Tilted(_map_inner(g, d.dist), g(d.rate), g(d.logmgf))
end
function map_params(g::G, d::TimeThinned) where {G}
    dist = _map_inner(g, d.dist)
    return TimeThinned(dist, _map_own(g, d.prob), g(d.mass))
end

# A law from another package may have a `primal_distribution` method only.
_map_inner(g::G, dist) where {G} = map_params(g, dist)
_map_inner(::typeof(primal), dist) = primal_distribution(dist)

# What a wrapper adds to the law inside. The numbers a function captures are out
# of reach unless it is opened, but what it returns can be made primal.
_map_own(g::G, x) where {G} = x
_map_own(g::G, x::Real) where {G} = g(x)
_map_own(g::G, x::AbstractArray{<:Real}) where {G} = map(g, x)
# Such as an index that a function captured.
_map_own(g::G, x::Union{Integer, AbstractArray{<:Integer}}) where {G} = x
_map_own(::typeof(primal), f::Function) = u -> primal(f(u))
_map_own(g::G, f::_Opened{F}) where {G, F} =
    _Opened{F}(map(x -> _map_own(g, x), f.captured))
_map_own(g::G, op::ThinOp) where {G} = ThinOp(g(op.factor))
function _map_own(g::G, e::PiecewiseEffect) where {G}
    return PiecewiseEffect(map(g, e.breaks), _map_own(g, e.multipliers))
end
_map_own(g::G, h::_Held) where {G} = h
function _map_own(g::G, s::_SegmentStarts) where {G}
    return _SegmentStarts(map(g, s.cumhaz), map(g, s.logS))
end
function _map_own(g::G, p::PiecewiseProbability) where {G}
    return PiecewiseProbability(map(g, p.breaks), map(g, p.probabilities))
end

# Make a call one step on a ReverseDiff tape, so that a compiled tape makes its
# choices again, such as the mesh of an integral, when it is used at other
# parameters. Off a tape the call is made as it is, because the shared rule is
# slower under Enzyme and Mooncake.
@inline function _replayed(
        f::F, d::D, args::Vararg{Any, N}
    ) where {F, D, N}
    _off_tape(D) && _off_tape(typeof(args)) && return f(d, args...)
    return forward_differentiated(f, _open(d), args...)
end

# Whether every number a type holds is a plain one. A number on a tape is not
# held in plain bits. Generated, because Mooncake would work out the answer
# again at each call.
function _holds_plain(@nospecialize(T))
    isbitstype(T) && return true
    T <: AbstractArray && return _holds_plain(eltype(T))
    return isconcretetype(T) && !(T <: Number) &&
        all(_holds_plain, fieldtypes(T))
end
@generated _off_tape(::Type{T}) where {T} = _holds_plain(T)

# A law with its functions opened, so that the numbers they capture are
# parameters like any other.
_open(x) = x
_open(f::Function) = _open_function(f)
_open(d::AbstractModifiedDistribution) = map_params(_open, d)
_map_inner(::typeof(_open), dist) = _open(dist)
_map_own(::typeof(_open), f::Function) = _open(f)

# With fixed breaks and a fixed support a point stays on its segment, so there
# is no choice to make again. The call is then recorded as it is, which is
# shorter than a step that goes through every break.
# `args` stay separate: as one tuple they grow when `f` comes back here through
# `cdf`, and Julia then gives up on the type.
_by_segment(f::F, d, args::Vararg{Any, N}) where {F, N} =
    _by_steps(f, d, _steps(d), args...)
function _by_steps(
        f::F, d, breaks, args::Vararg{Any, N}
    ) where {F, N}
    _is_settled(d.dist, breaks) && all(_is_fixed, args) && return f(d, args...)
    return _replayed(f, d, args...)
end
_steps(d::_PiecewiseModified) = d.effect.breaks
_steps(d::_PiecewiseThinned) = d.prob.breaks
_steps(d) = nothing

function _is_settled(dist, breaks)
    return _is_fixed(breaks) && _is_fixed(minimum(dist)) &&
        _is_fixed(maximum(dist))
end
_is_fixed(x) = false
_is_fixed(::Union{AbstractFloat, Integer, Tuple{}}) = true
_is_fixed(::AbstractArray{<:Union{AbstractFloat, Integer}}) = true

# A density checks the support alone when nothing in it has steps. A point mass
# is the exception, as its log is found one way in the bulk and another in the
# tail.
function _by_support(f::F, d, x) where {F}
    isempty(_point_places(d.dist)) || return _replayed(f, d, x)
    return _by_steps(f, d, _own_steps(d), x)
end
_own_steps(d) = ()
_own_steps(d::_PiecewiseThinned) = d.prob.breaks
