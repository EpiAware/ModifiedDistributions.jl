# Differentiable inversion of a bracketed root.

# The bracketed root on primal values. It is a constant to every backend:
# ForwardDiff and ReverseDiff see primals, and the Enzyme and Mooncake
# extensions mark it inactive, so no backend differentiates the bracketing
# loop. The Newton step below supplies the derivative.
_bracket_root(d, p::Real, tail::Symbol) = cdf_bracket_quantile(d, p; tail)

# `cdf_bracket_quantile` returns a constant, so a quantile taken from it alone
# has a zero derivative. One Newton step from the bracketed root restores the
# derivative by the implicit-function theorem: at the root `cdf(d, q) - p` is
# zero in value but carries the parameters' derivative, and the step divides
# it by the density. Where the density is zero or not finite (a support edge)
# the bracketed root is returned unchanged.
function _bracketed_quantile(d, p::Real)
    q = _bracket_root(d, p, :lower)
    _is_point_mass(d, q) && return _live_point(d, q)
    residual(x) = cdf(d, x) - p
    return _newton_step(residual, q, residual(q), pdf(d, q))
end

# The same step for an inverse log-survival: the slope of `logccdf` is the
# negative hazard, `-exp(logpdf - logccdf)`.
function _bracketed_invlogccdf(d, lp::Real)
    x = _bracket_root(d, lp, :logccdf)
    _is_point_mass(d, x) && return _live_point(d, x)
    residual(x) = logccdf(d, x) - lp
    slope = -exp(logpdf(d, x) - logccdf(d, x))
    return _newton_step(residual, x, residual(x), slope)
end

function _newton_step(residual, x, r, slope)
    r_p, slope_p = primal(r), primal(slope)
    step_p = r_p / slope_p
    usable = isfinite(r_p) && isfinite(slope_p) && !iszero(slope_p) &&
        isfinite(step_p)
    # Between two separate peaks the slope is nearly zero, and a long step from
    # rounding error can land far from the root.
    if usable && abs(step_p) > 0.01 * abs(x)
        usable = abs(primal(residual(x - step_p))) <= abs(r_p)
    end
    return x - (usable ? r / slope : zero(r / one(slope)))
end
