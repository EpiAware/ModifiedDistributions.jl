# A function that holds the values it captured as a field. EpiAwareADTools does
# not look inside a `Function`, so this is not one.
struct _Opened{F, V <: Tuple}
    captured::V
end
_Opened{F}(captured::V) where {F, V <: Tuple} = _Opened{F, V}(captured)

const _Callable = Union{Function, _Opened}

function _open_function(f::F) where {F <: Function}
    Base.issingletontype(F) && return f
    return _Opened{F}(ntuple(i -> getfield(f, i), Val(fieldcount(F))))
end

# The function is built again around the values it now holds. The type of each
# captured value is a parameter of the function's own type and changes with it.
@generated function (f::_Opened{F, V})(t) where {F, V}
    old, new = fieldtypes(F), fieldtypes(V)
    types = map(collect(F.parameters)) do P
        i = findfirst(==(P), old)
        return i === nothing ? P : new[i]
    end
    T = isempty(types) ? F : F.name.wrapper{types...}
    captured = [:(f.captured[$i]) for i in eachindex(new)]
    return :($(Expr(:new, T, captured...))(t))
end
