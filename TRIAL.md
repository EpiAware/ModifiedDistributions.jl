# Trial: MeasureBase inside ModifiedDistributions

An experiment for EpiAware/ProjectProposals#23.
It is not for merging, and nothing depends on it.
It uses MeasureBase 0.15.0, the registered version.

## What changed

- A thinned law is a `weightedmeasure`, and its `pdf`, `logpdf`, `cdf`, `logcdf`, `ccdf` and `quantile` come from that.
- The inverse log survival of an inner law is MeasureBase's `invlogcsmf`, in place of a solver with Newton steps.

## Result

- 30 fewer lines, out of about 8,200.
- 8,881 checks pass, 23 fail and 25 throw an error. All 8,941 pass on dev.

| Failing checks | Why |
|:--|:--|
| Thinning a law that may never happen | MeasureBase gives any distribution a total of one, so the `cdf` is 0.5 where 0.35 is right. There is no error. |
| Gradients at a thinning probability of zero, and past the end of the support | The weight is held as a logarithm, which has no slope at zero. |
| Laws that are not a subtype of `Distribution` | They cannot be converted to a measure. |
| Thinned laws with a point mass | MeasureBase has no `cdf` for them. |

## Laws MeasureBase cannot answer for

It has a density for each of these, or the parts of one, but no `cdf`, `quantile` or truncation:

- a rescaled and shifted law, as a pushforward
- a tilted law
- a law conditioned on an event, which also needs its probability

## Our laws inside MeasureBase

`asmeasure` accepts all of ours.
Scores, `cdf`, `quantile`, truncation and the move to a standard normal scale agree with ours at the points tried, with two exceptions:

- A weighted law's `cdf` has a slope of 0.011 in `x` where 0.221 is right, with no error.
- A thinned law is given a total of one.
