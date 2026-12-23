# A function that holds the values it captured as a field. EpiAwareADTools does
# not look inside a `Function`, so this is not one.
struct _Opened{F, V <: Tuple}
    captured::V
end
_Opened{F}(captured::V) where {F, V <: Tuple} = _Opened{F, V}(captured)

const _Callable = Union{Function, _Opened}

# A function that cannot be opened stays as it is. A compiled tape through it
# then throws an error when it is used again.
function _open_function(f::F) where {F <: Function}
    _can_open(F) || return f
    return _Opened{F}(ntuple(i -> _open(getfield(f, i)), Val(fieldcount(F))))
end

# Whether a function can hold captured numbers of another type. Its type has to
# have the type of each as a free parameter, which a `struct` with a field of a
# fixed type does not.
Base.@assume_effects :foldable function _can_open(::Type{F}) where {F}
    Base.issingletontype(F) && return false
    return all(T -> _can_change(F, T), fieldtypes(F))
end
function _can_change(::Type{F}, ::Type{T}) where {F, T}
    T <: Union{Integer, AbstractArray{<:Integer}} && return true
    changes = T <: Union{Real, AbstractArray{<:Real}} ||
        (T <: Function && _can_open(T))
    changes || return Base.issingletontype(T) ||
        (isbitstype(T) && !(T <: Function))
    free = Base.unwrap_unionall(F.name.wrapper).parameters
    at = findall(==(T), collect(F.parameters))
    return !isempty(at) && all(i -> free[i].ub in (Any, Real), at)
end

# The function is built again around the values it now holds. The type of each
# captured value is a parameter of the function's own type and changes with it.
@generated function (f::_Opened{F, V})(t) where {F, V}
    old, new = fieldtypes(F), fieldtypes(V)
    types = map(collect(F.parameters)) do P
        i = findfirst(==(P), old)
        return i === nothing ? P : new[i]
    end
    T = F.name.wrapper{types...}
    captured = [:(f.captured[$i]) for i in eachindex(new)]
    return :($(Expr(:new, T, captured...))(t))
end
