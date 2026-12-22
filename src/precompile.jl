# The README pipeline, so its first survival probability and its first printing do
# not compile. Left out of coverage: it runs at precompile time only.
# COV_EXCL_START
@setup_workload begin
    admission = Gamma(2.0, 1.0)
    @compile_workload begin
        modified = modify(admission, -0.7)
        lagged = affine(modified; shift = 0.5)
        pipeline = thin(lagged, 0.6)
        foreach(d -> ccdf(d, 3.0), (admission, modified, lagged, pipeline))
        sprint(show, MIME"text/plain"(), pipeline)
    end
end
# COV_EXCL_STOP
