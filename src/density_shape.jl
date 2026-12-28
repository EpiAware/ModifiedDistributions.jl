# How the density of a wrapped law is made up, for the quadrature of a sum in
# ConvolvedDistributions and of grouped records in ComposedDistributions:
# `mixture_parts` and `density_scale`.

# A layer that is linear in the density acts on each part of a mixture. An
# effect on the hazard is not, so a modified mixture stays whole.
mixture_parts(d::Affine) = _layer_parts(
    d, c -> affine(c; scale = d.scale, shift = d.shift)
)
mixture_parts(d::_Thinned) = _layer_parts(d, c -> thin(c, d.op.factor))
mixture_parts(d::TimeThinned) = _layer_parts(d, c -> TimeThinned(c, d.prob))

# One part is the law itself, and a tuple of one is how its type says so.
_layer_parts(d, f) = _layer_parts(d, f, mixture_parts(d.dist))
_layer_parts(d, f, ::Tuple{Any}) = ((1, d),)
_layer_parts(d, f, parts) = [(p, f(c)) for (p, c) in parts]

# A tilt moves weight to the parts that it favours.
mixture_parts(d::Tilted) = _tilted_parts(d, mixture_parts(d.dist))
_tilted_parts(d, ::Tuple{Any}) = ((1, d),)
_tilted_parts(d, parts) = [
    (p * exp(_tilt_logmgf(c, d.rate) - d.logmgf), tilt(c, d.rate))
        for (p, c) in parts
]

# A width of zero says that it is not known.
density_scale(d::Union{Weighted, _Thinned, TimeThinned}) =
    density_scale(d.dist)
# A density that is infinite at zero would be so at another time.
function density_scale(d::Affine)
    iszero(primal(d.shift)) || isfinite(_start_density(d.dist)) || return 0.0
    return Float64(primal(d.scale)) * density_scale(d.dist)
end
function _start_density(dist)
    plain = primal_distribution(dist)
    return pdf(plain, minimum(plain))
end

# A rate or a hazard added narrows the density. This is exact for an
# `Exponential`, whose width is half its mean. One taken away widens it.
_narrowed(width, rate) = width / (1 + 2 * max(rate, zero(rate)) * width)
density_scale(d::Tilted) =
    _narrowed(density_scale(d.dist), -Float64(primal(d.rate)))
density_scale(d::_IdentityModified) =
    _narrowed(density_scale(d.dist), Float64(primal(d.effect)))
density_scale(d::_LogModified) =
    _with_hazard_times(d.dist, exp(Float64(primal(d.effect))))
density_scale(d::_PiecewiseModified) = _with_hazard_times(
    d.dist, extrema(Float64 ∘ primal, d.effect.multipliers)...
)
# A hazard made smaller leaves an infinite density at a finite end.
function _with_hazard_times(dist, least, most = least)
    least < 1 && isfinite(primal(maximum(dist))) && return 0.0
    return density_scale(dist) / max(1.0, most)
end
