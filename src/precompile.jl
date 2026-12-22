# The README pipeline and a tilt, which is the first use of the numeric
# integrals. Left out of coverage: it runs at precompile time only.
# COV_EXCL_START
@setup_workload begin
    admission = Gamma(2.0, 1.0)
    @compile_workload begin
        modified = modify(admission, -0.7)
        lagged = affine(modified; shift = 0.5)
        pipeline = thin(lagged, 0.6)
        foreach(d -> ccdf(d, 3.0), (admission, modified, lagged, pipeline))
        sprint(show, MIME"text/plain"(), pipeline)
        tilted = tilt(LogNormal(1.5, 0.5), -0.2)
        logpdf(tilted, 3.0)
        cdf(tilted, 3.0)
        mean(tilted)
    end
end
# COV_EXCL_STOP
