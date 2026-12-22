# How the parameters of each wrapper are found and replaced, for
# `EpiAwareADTools.forward_differentiated`. That makes a call one node on a
# ReverseDiff tape, so the choices a numeric integral makes from the values,
# such as its range and mesh, are made again when a compiled tape is reused.
#
# A stored normaliser or mass is a parameter of its own here, so it is not
# worked out again. Its own node on the tape carries what it depends on.

function map_params(g::G, d::Affine) where {G}
    return Affine(map_params(g, d.dist), promote(g(d.scale), g(d.shift))...)
end
map_params(g::G, d::Weighted) where {G} =
    Weighted(map_params(g, d.dist), _map_own(g, d.weight))
map_params(g::G, d::Transformed) where {G} =
    Transformed(map_params(g, d.dist), _map_own(g, d.op))
function map_params(g::G, d::Modified) where {G}
    return Modified(map_params(g, d.dist), _map_own(g, d.effect), d.link)
end
function map_params(g::G, d::Tilted) where {G}
    return Tilted(map_params(g, d.dist), g(d.rate), g(d.logmgf))
end
function map_params(g::G, d::TimeThinned) where {G}
    return TimeThinned(
        map_params(g, d.dist), _map_own(g, d.prob), g(d.mass)
    )
end

# What a wrapper adds to the law inside.
_map_own(g, x) = x
_map_own(g, x::Real) = g(x)
_map_own(g, x::AbstractVector{<:Real}) = map(g, x)
_map_own(g, x::ThinOp) = ThinOp(g(x.factor))
_map_own(g, x::PiecewiseEffect) =
    PiecewiseEffect(map(g, x.breaks), map(g, x.multipliers))
_map_own(g, x::PiecewiseProbability) =
    PiecewiseProbability(map(g, x.breaks), map(g, x.probabilities))
