@testset "winsorize" begin

    Random.seed!(3);
    x1 = rand(100);
    x2 = Vector{Union{Float64, Missing}}(rand(Float64, 100)); x2[rand(collect(1:100), 5)] .= missing;

# --- tests on non-missing vectors
    x1_win = winsorize(x1, probs=(0.05, 0.95), verbose=true);
    @test findall(x1 .!= x1_win) == [4, 15, 26, 32, 40, 44, 52, 59, 64, 97]

    x1_win = winsorize(x1; verbose=true);
    @test findall(x1 .!= x1_win) == []

    x1_win = winsorize(x1; cutpoints=(0.01, 0.99), verbose=true)
    @test findall(x1 .!= x1_win) == [4, 26, 52]

    x1_win = winsorize(x1; cutpoints=(0, 0.9), verbose=true)
    @test isequal(minimum(x1), minimum(x1_win))

# --- tests with some missing
    x2_win = winsorize(x2, probs=(0.02, 0.98), verbose=true);
    @test size(x2) == size(x2_win)
    @test findall(skipmissing(x2 .!= x2_win)) == [5, 41, 83, 91]

    x2_win = winsorize(x2; verbose=true)
    @test size(x2) == size(x2_win)
    @test findall(skipmissing(x2 .!= x2_win)) == []

    x2_win = winsorize(x2; cutpoints=(0.05, 0.95), verbose=true)
    @test size(x2) == size(x2_win)
    @test findall(skipmissing(x2 .!= x2_win)) == [5, 17, 41, 42, 65, 83, 91]

# --- tests to do: with replace
    x2_win = winsorize(x2; cutpoints=(0.05, 0.95), replace_value=(missing, missing), verbose=true)
    @test size(x2) == size(x2_win)
    @test findall(ismissing.(x2) .!= ismissing.(x2_win)) == [5, 17, 41, 42, 65, 83, 91]

    x2_win = winsorize(x2; cutpoints=(0.05, 0.95), replace_value=missing, verbose=true)
    @test size(x2) == size(x2_win)
    @test findall(ismissing.(x2) .!= ismissing.(x2_win)) == [5, 17, 41, 42, 65, 83, 91]

    x2_win = winsorize(x2; cutpoints=(0.05, 0.95), replace_value=(-1.0, 1.0), verbose=true)
    @test size(x2) == size(x2_win)
    @test findall(v -> v ∈ (-1.0, 1.0), skipmissing(x2_win)) == [5, 17, 41, 42, 65, 83, 91]

    # we check that this works if the type of replace is slightly different ...
    # maybe we want to change this ...
    x2_win = winsorize(x2; cutpoints=(0.05, 0.95), replace_value=(-1, 1), verbose=true)
    @test size(x2) == size(x2_win)
    @test findall(v -> v ∈ (-1.0, 1.0), skipmissing(x2_win)) == [5, 17, 41, 42, 65, 83, 91]

end


@testset "winsorize - custom IQR" begin
    Random.seed!(42)
    x = randn(1000)  # standard normal: outliers likely beyond ~3σ

    # default IQR=3 should keep most data
    w_default = winsorize(x)
    n_changed_default = count(x .!= w_default)

    # IQR=1 should clip more aggressively
    w_tight = winsorize(x, IQR=1)
    n_changed_tight = count(x .!= w_tight)
    @test n_changed_tight > n_changed_default

    # IQR=100 should clip almost nothing
    w_loose = winsorize(x, IQR=100)
    @test count(x .!= w_loose) == 0
end


@testset "winsorize - edge cases" begin
    # all identical values: nothing to winsorize
    x_same = fill(5.0, 50)
    w = winsorize(x_same, probs=(0.05, 0.95))
    @test w == x_same

    # single-element vector
    x_one = [3.14]
    w = winsorize(x_one, probs=(0.1, 0.9))
    @test w == x_one

    # integer vector
    x_int = collect(1:100)
    w = winsorize(x_int, probs=(0.05, 0.95))
    @test length(w) == 100
    @test minimum(w) >= minimum(x_int)
    @test maximum(w) <= maximum(x_int)
    @test count(w .!= x_int) > 0  # some values should be clipped

    # one-sided winsorize: only clip top
    Random.seed!(1)
    x = rand(100)
    w = winsorize(x, cutpoints=(minimum(x), 0.5))
    @test minimum(w) == minimum(x)  # bottom unchanged
    @test maximum(w) <= 0.5

    # one-sided: only clip bottom
    w = winsorize(x, cutpoints=(0.5, maximum(x)))
    @test minimum(w) >= 0.5
    @test maximum(w) == maximum(x)  # top unchanged
end


@testset "winsorize - all missing" begin
    x_all_missing = Vector{Union{Float64, Missing}}(fill(missing, 10))
    # probs path uses skipmissing which will be empty - quantile on empty should error
    @test_throws Exception winsorize(x_all_missing, probs=(0.05, 0.95))
end


@testset "winsorize - error paths" begin
    # empty vector
    @test_throws Exception winsorize(Float64[])

    # invalid probability bounds
    @test_throws Exception winsorize([1.0, 2.0, 3.0], probs=(-0.1, 0.9))
    @test_throws Exception winsorize([1.0, 2.0, 3.0], probs=(0.1, 1.1))
end


# --------------------------------------------------------------------------------------------------
@testset "winsorize - exact values" begin
    x = [100.0, 0.0, 3.0, 1.0, 4.0, 2.0]        # quartiles 1.25, 2.5, 3.75

    # default: median +- 3 (q75 - q25) = (-5, 10)
    @test winsorize(x) == [10.0, 0.0, 3.0, 1.0, 4.0, 2.0]
    @test winsorize(-x) == -winsorize(x)
    @test winsorize(x, IQR=0.5) == [3.75, 1.25, 3.0, 1.25, 3.75, 2.0]

    # probabilities, in either order
    y = collect(0.0:100.0)
    @test winsorize(y, probs=(0.05, 0.9)) ≈ clamp.(y, 5, 90)
    @test winsorize(y, probs=(0.9, 0.05)) ≈ clamp.(y, 5, 90)
    # 0 and 1 leave that side alone
    @test winsorize(y, probs=(0, 0.8)) ≈ clamp.(y, 0, 80)
    @test winsorize(y, probs=(0.2, 1)) ≈ clamp.(y, 20, 100)
    @test winsorize(y, probs=(0, 1)) == y
    # probabilities win over cutpoints
    @test winsorize(y, probs=(0.05, 0.9), cutpoints=(40, 60)) ≈ clamp.(y, 5, 90)

    # cutpoints: values equal to a cutpoint are kept
    @test winsorize(x, cutpoints=(1, 4)) == [4.0, 1.0, 3.0, 1.0, 4.0, 2.0]
    @test winsorize(x, cutpoints=(1, 4), replace_value=(-9.0, 9.0)) == [9.0, -9.0, 3.0, 1.0, 4.0, 2.0]
    @test isequal(winsorize(x, cutpoints=(1, 4), replace_value=missing),
                  [missing, missing, 3.0, 1.0, 4.0, 2.0])
    @test isequal(winsorize(x, probs=(0, 0.9), replace_value=(missing, missing)),
                  [missing, 0.0, 3.0, 1.0, 4.0, 2.0])
    @test winsorize([0, 5, 10], cutpoints=(2, 8)) == [2, 5, 8]
    @test winsorize([0, 5, 10], cutpoints=(2.5, 7.5)) == [2.5, 5, 7.5]
end


@testset "winsorize - missing, copies and groups" begin
    x = Union{Missing, Float64}[100.0, missing, 0.0, 3.0, 1.0, missing, 4.0, 2.0]
    expected = [10.0, missing, 0.0, 3.0, 1.0, missing, 4.0, 2.0]
    @test isequal(winsorize(x), expected)
    @test isequal(winsorize(x, probs=(0, 1)), x)
    # the 0.8 quantile is 4.0 up to rounding (Statistics on Julia 1.10 gives 4.000000000000085)
    x_win = winsorize(x, probs=(0, 0.8))
    @test isequal(ismissing.(x_win), ismissing.(x))
    @test collect(skipmissing(x_win)) ≈ [4.0, 0.0, 3.0, 1.0, 4.0, 2.0]
    # replace only one side by missing
    @test isequal(winsorize(x, cutpoints=(1, 4), replace_value=(missing, 4.5)),
                  [4.5, missing, missing, 3.0, 1.0, missing, 4.0, 2.0])

    # always a new vector, even if nothing is replaced
    y = [1.0, 2.0, 3.0]
    y_win = winsorize(y, cutpoints=(0, 5))
    @test y_win == y
    @test y_win !== y
    winsorize(y, cutpoints=(2, 2))
    @test y == [1.0, 2.0, 3.0]
    @test winsorize(view(y, 2:3), cutpoints=(0, 2.5)) == [2.0, 2.5]

    # by group: each group has its own cutpoints
    df = DataFrame(g = repeat(["a", "b"], inner=6), x = [0.0, 1, 2, 3, 4, 100, 0, 10, 20, 30, 40, 1000])
    transform!(groupby(df, :g), :x => (x -> winsorize(x)) => :x_win)
    @test df.x_win == [0.0, 1, 2, 3, 4, 10, 0, 10, 20, 30, 40, 100]
end


@testset "winsorize - messages" begin
    x = [1.0, 2.0, 3.0]
    x_m = [1.0, missing, 3.0]
    @test_logs (:info, r"missing data skipped") winsorize(x_m, probs=(0.1, 0.9), verbose=true)
    @test_logs (:info, r"input cutpoints ignored") winsorize(x, probs=(0.1, 0.9), cutpoints=(1, 2), verbose=true)
    @test_logs (:info, r"Inferred cutpoints are ... \(-1.0, 5.0\) \(using interquartile range x 3") winsorize(x, verbose=true)
    @test_logs (:info, r"missing data skipped") (:info, r"Inferred cutpoints") winsorize(x_m, verbose=true)
    @test_logs winsorize(x_m)
    @test_logs winsorize(x_m, probs=(0.1, 0.9), cutpoints=(1, 2))

    @test_throws r"input vector is empty" winsorize(Float64[])
    @test_throws r"probabilities must be in \[0, 1\]" winsorize(x, probs=(-0.1, 0.9))
    @test_throws r"probabilities must be in \[0, 1\]" winsorize(x, probs=(0.1, 1.1))
end


@testset "winsorize - edge cases" begin
    # bounds in either order
    @test winsorize([1.0, 2.0, 3.0, 4.0, 5.0], cutpoints=(4.0, 2.0)) == [2.0, 2.0, 3.0, 4.0, 4.0]
    @test winsorize([1, 2, 3, 4, 5], cutpoints=(4, 2), replace_value=(-1, 99)) == [-1, 2, 3, 4, 99]
    @test_throws r"IQR must be positive or zero" winsorize([0, 5, 10], IQR=-1)

    # a replacement on one side, missing on the other
    @test isequal(
        winsorize([0, 5, 10, missing], cutpoints=(2, 8), replace_value=(missing, 7.5)),
        [missing, 5, 7.5, missing])
    @test isequal(winsorize([0, 5, 10], cutpoints=(2, 8), replace_value=(missing, 7.5)), [missing, 5, 7.5])
    @test isequal(winsorize([0, 5, 10], cutpoints=(2, 8), replace_value=(1, missing)), [1, 5, missing])
end
