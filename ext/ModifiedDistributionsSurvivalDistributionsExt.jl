# ModifiedDistributions × SurvivalDistributions
#
# Specialises `SurvivalDistributions.hazard`, `SurvivalDistributions.loghazard`,
# and `SurvivalDistributions.cumhazard` on modified distributions so cumulative
# hazards evaluate directly in log-survival space (`-logccdf`) and instantaneous
# hazards avoid `pdf / ccdf` cancellation and quadrature overhead.
#
# Function owner: SurvivalDistributions. Type owner: ModifiedDistributions.
# No piracy.
module ModifiedDistributionsSurvivalDistributionsExt

using Distributions: Continuous, Discrete, UnivariateDistribution, insupport,
    logccdf, logpdf
using SurvivalDistributions: SurvivalDistributions
import SurvivalDistributions: cumhazard, hazard, loghazard
using ModifiedDistributions: Affine, Modified, ThinOp, Transformed, Weighted,
    get_dist,
    _LogModified, _IdentityModified, _NumericModified, _affine_inv,
    _base_hazard, _base_loghazard, _mod_hazard,
    _PiecewiseModified, _piecewise_segment

function _out_of_support_type(d::Modified, t::Real)
    eff = d.effect
    return if eff isa Real
        float(promote_type(typeof(t), typeof(eff)))
    else
        float(typeof(t))
    end
end

function cumhazard(d::Modified, t::Real)
    return -logccdf(d, t)
end

function hazard(d::_LogModified, t::Real)
    if !insupport(d, t)
        return zero(_out_of_support_type(d, t))
    end
    return exp(d.effect) * _base_hazard(d.dist, t)
end

function loghazard(d::_LogModified, t::Real)
    if !insupport(d, t)
        return oftype(zero(_out_of_support_type(d, t)), -Inf)
    end
    return d.effect + _base_loghazard(d.dist, t)
end

function hazard(d::_IdentityModified, t::Real)
    if !insupport(d, t)
        return zero(_out_of_support_type(d, t))
    end
    β = d.effect
    hstar = _base_hazard(d.dist, t) + β
    return β < zero(β) ? max(hstar, zero(hstar)) : hstar
end

function loghazard(d::_IdentityModified, t::Real)
    if !insupport(d, t)
        return oftype(zero(_out_of_support_type(d, t)), -Inf)
    end
    β = d.effect
    hstar = _base_hazard(d.dist, t) + β
    return hstar > zero(hstar) ? log(hstar) : oftype(float(hstar), -Inf)
end

# Piecewise-constant multiplier: segment i scales the whole base hazard, so the
# hazard is the active multiplier times the base hazard.
function hazard(d::_PiecewiseModified, t::Real)
    if !insupport(d, t)
        return zero(_out_of_support_type(d, t))
    end
    m = d.effect.multipliers[_piecewise_segment(d.effect.breaks, t)]
    return m * _base_hazard(d.dist, t)
end

function loghazard(d::_PiecewiseModified, t::Real)
    if !insupport(d, t)
        return oftype(zero(_out_of_support_type(d, t)), -Inf)
    end
    m = d.effect.multipliers[_piecewise_segment(d.effect.breaks, t)]
    return if m > zero(m)
        log(m) + _base_loghazard(d.dist, t)
    else
        oftype(float(m), -Inf)
    end
end

function hazard(d::_NumericModified, t::Real)
    if !insupport(d, t)
        return zero(_out_of_support_type(d, t))
    end
    return _mod_hazard(d, t)
end

function loghazard(d::_NumericModified, t::Real)
    if !insupport(d, t)
        return oftype(zero(_out_of_support_type(d, t)), -Inf)
    end
    hstar = _mod_hazard(d, t)
    return hstar > zero(hstar) ? log(hstar) : oftype(float(hstar), -Inf)
end

# Affine change of variables: continuous uses
# h_Y(y) = h_X((y - shift)/scale) / scale, while discrete mass transforms
# without the 1 / scale Jacobian.
function hazard(
        d::Affine{<:UnivariateDistribution, <:Real, Continuous}, y::Real
    )
    return hazard(d.dist, _affine_inv(d, y)) / d.scale
end

function hazard(d::Affine{<:UnivariateDistribution, <:Real, Discrete}, y::Real)
    return hazard(d.dist, _affine_inv(d, y))
end

function loghazard(
        d::Affine{<:UnivariateDistribution, <:Real, Continuous}, y::Real
    )
    return loghazard(d.dist, _affine_inv(d, y)) - log(d.scale)
end

function loghazard(
        d::Affine{<:UnivariateDistribution, <:Real, Discrete}, y::Real
    )
    return loghazard(d.dist, _affine_inv(d, y))
end

function cumhazard(d::Affine, y::Real)
    return cumhazard(d.dist, _affine_inv(d, y))
end

# A weight or a series op leaves the law alone, so its hazards are the wrapped
# law's.
function hazard(d::Union{Weighted, Transformed}, t::Real)
    return hazard(get_dist(d), t)
end

function loghazard(d::Union{Weighted, Transformed}, t::Real)
    return loghazard(get_dist(d), t)
end

function cumhazard(d::Union{Weighted, Transformed}, t::Real)
    return cumhazard(get_dist(d), t)
end

# A thinned event may never happen, which lowers its hazard as time passes
# without one.
const _Thinned = Transformed{<:Any, <:ThinOp}
loghazard(d::_Thinned, t::Real) = logpdf(d, t) - logccdf(d, t)
hazard(d::_Thinned, t::Real) = exp(loghazard(d, t))
cumhazard(d::_Thinned, t::Real) = -logccdf(d, t)

end # module
