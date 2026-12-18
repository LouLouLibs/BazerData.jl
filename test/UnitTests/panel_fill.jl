@testset "panel_fill" begin

# include("./src/PanelData.jl")

    df1 = DataFrame(        # missing t=2 for id=1
        id = [1,1,2,2,2],
        t  = [1,4,1,2,4],
        a  = [1,1,1,0,0])

    df2 = DataFrame(        # missing t=2 for id=1
        id = ["a","a","b","b","c","c","c"],
        t  = [1,4,8,9,1,2,4],
        v1  = [1,1,1,6,6,0,0],
        v2  = [1,2,3,6,6,4,5],
        v3  = [1,5,4,6,6,15,12.25])

    df3 = DataFrame(        # missing t=2 for id=1
        id = ["a","a", "b","b", "c","c","c", "d","d","d","d"],
        t  = [Date(1990, 1, 1), Date(1990, 4, 1), Date(1990, 8, 1), Date(1990, 9, 1),
              Date(1990, 1, 1), Date(1990, 2, 1), Date(1990, 4, 1),
              Date(1999, 11, 10), Date(1999, 12, 21), Date(2000, 2, 5), Date(2000, 4, 1)],
        v1 = [1,1, 1,6, 6,0,0, 1,4,11,13],
        v2 = [1,2,3,6,6,4,5, 1,2,3,4],
        v3 = [1,5,4,6,6,15,12.25, 21,22.5,17.2,1])

    # --- test for df1
    @testset "DF1" begin
        df1_test = panel_fill(df1, :id, :t, :a,
            gap=1, method=:backwards, uniquecheck=true, flag=true)
        @test isequal(
            select(subset(df1_test, :flag => ByRow(==(:backwards))), :a),
            DataFrame(a = [1.0, 1.0, 0.0]))
        # TODO clean up this t est
        df1_test = panel_fill(df1, :id, :t, :a,
            gap=1, method=:backwards, uniquecheck=true, flag=true)
        @test isequal(nrow(df1_test), 8)
    end

    # --- test  for df2 multiple variables
    @testset "DF2" begin
        df2_test = panel_fill(df2, :id, :t, [:v1, :v2, :v3],
            gap=1, method=:backwards, uniquecheck=true, flag=true)
        @test isequal(
            select(subset(df2_test, :flag => ByRow(==(:backwards))), r"v"),
            DataFrame(v1 = [1.0, 1.0, 0.0], v2 = [1.0, 1.0, 4.0], v3 = [1.0, 1.0, 15.0]))

        df2_test = panel_fill(df2, :id, :t, :v1,
            gap=1, method=:backwards, uniquecheck=true, flag=true)
        @test isequal((nrow(df2_test), nrow(filter(:v2 => !ismissing, df2_test))),
                    (10, 7))
    end


    # --- test for df3 multiple variables and dates
    @testset "DF3" begin
        # test with dates backwards
        df3_test = panel_fill(df3, :id, :t, [:v1, :v2, :v3],
            gap=Month(1), method=:backwards, uniquecheck=true, flag=true)
        @test isequal(
            select(subset(df3_test, :flag => ByRow(==(:backwards))), r"v"),
            DataFrame(v1 = [1.0, 1.0, 0.0, 4.0, 11.0],
                      v2 = [1.0, 1.0, 4.0, 2.0, 3.0],
                      v3 = [1.0, 1.0, 15.0, 22.5, 17.2]))

        # test in place with dates forwards and only fill some variables and not others
        df3_test = copy(df3)
        panel_fill!(df3_test, :id, :t, [:v2],
            gap=Month(1), method=:forwards, uniquecheck=true, flag=true)
        @test isequal(
            select(subset(df3_test, :flag => ByRow(==(:forwards)), skipmissing=true), :v1, :v2),
            DataFrame(v1 = repeat([missing], inner=5), v2 = [2.0, 2.0, 5.0, 3.0, 4.0]))

        # linear interpolation
        df3_test = panel_fill(df3, :id, :t, [:v1, :v2, :v3],
            gap=Month(1), method=:linear, uniquecheck=true, flag=true)
        @test isapprox(
            select(subset(df3_test, :flag => ByRow(==(:linear)), skipmissing=true), r"v") ,
            DataFrame(
                v1 = [1.0, 1.0, 0.0, 7.5 , 12.0],
                v2 = [1.333, 1.666, 4.5, 2.5, 3.5],
                v3 = [2.3333, 3.666, 13.625, 19.85, 9.1]),
            atol = 0.01)

        # nearest
        df3_test = panel_fill(df3, :id, :t, :v1,
            gap=Month(1), method=:nearest, uniquecheck=true, flag=true)
        @test isequal(
            select(subset(df3_test, :flag => ByRow(==(:nearest)), skipmissing=true), :v1),
            DataFrame(v1 = [1.0, 1.0, 0.0, 11.0, 13.0]))

        # -- different time periods
        df3_test = panel_fill(df3, :id, :t, [:v1, :v2, :v3],
            gap=Day(10), method=:forwards, uniquecheck=true, flag=true)
        @test isequal(nrow(df3_test) , 39)

    end

end


@testset "panel_fill - flag=false" begin
    df = DataFrame(id = [1, 1, 2, 2], t = [1, 3, 1, 4], v = [10, 20, 30, 40])
    result = panel_fill(df, :id, :t, :v, gap=1, method=:backwards, flag=false)
    @test !("flag" in names(result))
    @test nrow(result) > nrow(df)  # should have filled rows
end


@testset "panel_fill - invalid method" begin
    df = DataFrame(id = [1, 1], t = [1, 3], v = [10, 20])
    @test_throws Exception panel_fill(df, :id, :t, :v, gap=1, method=:invalid_method)
end


@testset "panel_fill - type mismatch" begin
    # DatePeriod gap with integer time variable
    df = DataFrame(id = [1, 1], t = [1, 3], v = [10, 20])
    @test_throws Exception panel_fill(df, :id, :t, :v, gap=Month(1))
end


@testset "panel_fill - non-unique warning" begin
    df = DataFrame(id = [1, 1, 1], t = [1, 2, 3], v = [10, 20, 30])
    # non-unique: add a duplicate
    df_dup = vcat(df, DataFrame(id = [1], t = [2], v = [99]))
    # should warn about non-unique observations
    err = @test_logs (:warn, r"non unique"i) caught(() -> panel_fill(df_dup, :id, :t, :v,
        gap=1, method=:backwards, uniquecheck=true, flag=true))
    # BUG: the duplicate then fails inside `range`. Skipping the pair or a clear error are both fine.
    @test_broken isnothing(err) || !contains(sprint(showerror, err), "step cannot be zero")
end


@testset "panel_fill - no gaps to fill" begin
    # consecutive time values, nothing to interpolate
    df = DataFrame(id = [1, 1, 1], t = [1, 2, 3], v = [10, 20, 30])
    result = panel_fill(df, :id, :t, :v, gap=1, method=:backwards, flag=true)
    @test nrow(result) == 3  # no new rows added
    @test all(result.flag .== :original)
end


# --------------------------------------------------------------------------------------------------
@testset "panel_fill - exact output" begin
    df = DataFrame(id = [1, 1, 2, 2], t = [1, 4, 1, 2], v = [10.0, 40.0, 5.0, 6.0])

    for (method, filled) in [:backwards => [10.0, 10.0], :forwards => [40.0, 40.0],
                             :nearest => [10.0, 40.0], :linear => [20.0, 30.0]]
        @test same_panel(
            panel_fill(df, :id, :t, :v, method=method, flag=true),
            DataFrame(id = [1, 1, 1, 1, 2, 2], t = [1, 2, 3, 4, 1, 2],
                      v = [10.0; filled; 40.0; 5.0; 6.0],
                      flag = [:original, method, method, :original, :original, :original]))
    end

    # defaults: gap=1, backwards, no flag
    @test isequal(panel_fill(df, :id, :t, :v),
        DataFrame(id = [1, 1, 1, 1, 2, 2], t = [1, 2, 3, 4, 1, 2],
                  v = [10.0, 10.0, 10.0, 40.0, 5.0, 6.0]))

    # gap larger than one, on a grid that divides the spacing
    df_gap = DataFrame(id = 1, t = [0, 6], v = [0.0, 6.0])
    @test same_panel(panel_fill(df_gap, :id, :t, :v, gap=2, method=:linear),
        DataFrame(id = 1, t = [0, 2, 4, 6], v = [0.0, 2.0, 4.0, 6.0]))
    @test same_panel(panel_fill(df_gap, :id, :t, :v, gap=3, method=:linear),
        DataFrame(id = 1, t = [0, 3, 6], v = [0.0, 3.0, 6.0]))

    # unequal gaps within an id, and negative times
    df_uneven = DataFrame(id = 1, t = [-3, -1, 0, 3], v = [0.0, 2.0, 5.0, 8.0])
    @test same_panel(panel_fill(df_uneven, :id, :t, :v, method=:linear),
        DataFrame(id = 1, t = -3:3, v = [0.0, 1.0, 2.0, 5.0, 6.0, 7.0, 8.0]))
end


@testset "panel_fill - rows, columns and ids" begin
    # columns that are not filled are missing in new rows; observed rows keep their values
    df = DataFrame(id = ["b", "a", "b", "a"], t = [3, 2, 1, 1], v = [3.0, 2.0, 1.0, 0.0],
                   w = ["b3", "a2", "b1", "a1"])
    df_copy = copy(df)
    expected = DataFrame(id = ["a", "a", "b", "b", "b"], t = [1, 2, 1, 2, 3],
                         v = [0.0, 2.0, 1.0, 1.0, 3.0], w = ["a1", "a2", "b1", missing, "b3"])
    @test isequal(panel_fill(df, :id, :t, :v), expected)
    @test isequal(df, df_copy)                          # input not modified

    # the in-place version modifies and returns its argument
    result = panel_fill!(df, :id, :t, :v)
    @test result === df
    @test isequal(df, expected)

    # an id with one row is left alone when another id has gaps
    df_single = DataFrame(id = [1, 2, 2], t = [5, 1, 3], v = [9.0, 1.0, 2.0])
    @test isequal(panel_fill(df_single, :id, :t, :v),
        DataFrame(id = [1, 2, 2, 2], t = [5, 1, 2, 3], v = [9.0, 1.0, 1.0, 2.0]))

    # rows with a missing id form their own group
    df_missid = DataFrame(id = [missing, missing, 1], t = [1, 3, 2], v = [1.0, 2.0, 5.0])
    @test isequal(panel_fill(df_missid, :id, :t, :v),
        DataFrame(id = [1, missing, missing, missing], t = [2, 1, 2, 3], v = [5.0, 1.0, 1.0, 2.0]))

    # clean data does not warn, with or without the check
    @test_logs panel_fill(df_single, :id, :t, :v, uniquecheck=true)
    @test_logs panel_fill(df_single, :id, :t, :v, uniquecheck=false)
end


@testset "panel_fill - date gaps" begin
    fill_dates(t, gap) = panel_fill(DataFrame(id = 1, t = t, v = [0.0, 3.0]), :id, :t, :v,
                                    gap=gap, method=:linear)
    for (gap, dates) in [
            Day(1)     => [Date(2020, 2, 28), Date(2020, 2, 29), Date(2020, 3, 1), Date(2020, 3, 2)],
            Week(1)    => [Date(2024, 1, 1), Date(2024, 1, 8), Date(2024, 1, 15), Date(2024, 1, 22)],
            Month(1)   => [Date(2019, 11, 1), Date(2019, 12, 1), Date(2020, 1, 1), Date(2020, 2, 1)],
            Quarter(1) => [Date(2019, 7, 1), Date(2019, 10, 1), Date(2020, 1, 1), Date(2020, 4, 1)],
            Year(1)    => [Date(2018), Date(2019), Date(2020), Date(2021)],
            Day(1)     => DateTime(2019, 12, 30):Day(1):DateTime(2020, 1, 2),
            Month(1)   => DateTime(2019, 11):Month(1):DateTime(2020, 2)]
        # dates on the grid: no rounding, so no warning
        result = @test_logs fill_dates([dates[1], dates[4]], gap)
        @test same_panel(result, DataFrame(id = 1, t = dates, v = [0.0, 1.0, 2.0, 3.0]))
        @test eltype(result.t) == eltype(dates)
    end

    # dates off the grid: warn, keep the observed rows, fill the months in between
    df = DataFrame(id = 1, t = [Date(2020, 1, 31), Date(2020, 4, 2)], v = [1.0, 4.0])
    result = @test_logs (:warn, r"rounded time variables"i) panel_fill(df, :id, :t, :v,
        gap=Month(1), method=:linear, flag=true)
    @test result.v ≈ [1.0, 2.0, 3.0, 4.0]
    @test result.t[[1, 4]] == df.t
    @test yearmonth.(result.t) == [(2020, 1), (2020, 2), (2020, 3), (2020, 4)]
    @test result.flag == [:original, :linear, :linear, :original]
end


@testset "panel_fill - error messages" begin
    df = DataFrame(id = [1, 1], t = [1, 3], v = [10, 20])
    @test_throws r"Method invalid_method not available" panel_fill(df, :id, :t, :v, method=:invalid_method)
    @test_throws r"do not match" panel_fill(df, :id, :t, :v, gap=Month(1))
    @test_throws ArgumentError panel_fill(df, :id, :t, :not_a_column)
end


@testset "panel_fill - known bugs" begin
    one_id(t, v; kwargs...) = panel_fill(DataFrame(id = 1, t = t, v = v), :id, :t, :v; kwargs...)

    # BUG: the last fill point is dropped when `gap` does not divide the spacing ...
    @test_broken one_id([1, 4], [0.0, 3.0], gap=2).t == [1, 3, 4]
    # ... and linear weights count rows instead of elapsed time
    @test_broken same_panel(one_id([1, 6], [0.0, 5.0], gap=2, method=:linear),
        DataFrame(id = 1, t = [1, 3, 5, 6], v = [0.0, 2.0, 4.0, 5.0]))

    # BUG: errors when no id has two rows
    df_single = DataFrame(id = [1, 2], t = [1, 3], v = [1.0, 2.0])
    @test_broken isequal(panel_fill(df_single, :id, :t, :v), df_single)
    @test_broken panel_fill(df_single, :id, :t, :v, flag=true).flag == [:original, :original]
    @test_broken isequal(one_id(Int[], Float64[]), DataFrame(id = Int[], t = Int[], v = Float64[]))

    # BUG: distinct dates in the same period fail inside `range`, without the duplicate warning
    df_round = DataFrame(id = 1, t = [Date(2020, 1, 5), Date(2020, 1, 20), Date(2020, 4, 1)], v = 1.0:3.0)
    err = caught(() -> panel_fill(df_round, :id, :t, :v, gap=Month(1)))
    @test_broken isnothing(err) || !contains(sprint(showerror, err), "step cannot be zero")

    # BUG: the in-place version leaves its argument sorted and with an extra column after an error
    df = DataFrame(id = [1, 1], t = [3, 1], v = [30.0, 10.0])
    df_before = copy(df)
    @test_throws ErrorException panel_fill!(df, :id, :t, :v, method=:bad)
    @test_broken isequal(df, df_before)

    # BUG: existing columns named like the helper columns are overwritten or removed
    df = DataFrame(id = 1, t = [1, 3], v = [1.0, 3.0], flag = ["keep", "me"])
    result = try panel_fill(df, :id, :t, :v, flag=true) catch e; e end
    @test_broken is_clear_error(result) || result.flag[[1, 3]] == ["keep", "me"]
    df = DataFrame(id = 1, t = [1, 3], v = [1.0, 3.0], t_rounded = ["keep", "me"])
    result = try panel_fill(df, :id, :t, :v) catch e; e end
    @test_broken is_clear_error(result) || result.t_rounded[[1, 3]] == ["keep", "me"]

    # BUG: carrying a value needs no arithmetic, but non-numeric values fail
    @test_broken one_id([1, 3], ["A", "B"]).v == ["A", "A", "B"]
    @test_broken one_id([1, 3], [Date(2020), Date(2021)], method=:forwards).v ==
        [Date(2020), Date(2021), Date(2021)]
    # BUG: integers go through Float64, which changes large observed values
    @test_broken one_id([1, 2], [2^53 + 1, 2^53 + 3]).v == [2^53 + 1, 2^53 + 3]

    # BUG: a column that allows missing is rejected even when no date is missing
    dates = [Date(2020, 1, 1), Date(2020, 3, 1)]
    @test_broken one_id(Vector{Union{Missing, Date}}(dates), [1.0, 3.0], gap=Month(1)).v == [1.0, 1.0, 3.0]
    # BUG: date column with the default gap fails with a MethodError
    @test_broken !(caught(() -> one_id(dates, [1.0, 3.0])) isa MethodError)

    # BUG: a negative gap is ignored; it should be refused
    @test_broken is_clear_error(caught(() -> one_id([1, 3], [1.0, 3.0], gap=-1)))

    # BUG: the time difference overflows for small integer types
    @test_broken nrow(one_id(Int8[-100, 100], [0.0, 1.0])) == 201

    # BUG: documented as taking an AbstractDataFrame, but views are refused
    df = DataFrame(id = 1, t = [1, 3], v = [1.0, 3.0])
    @test_broken panel_fill(view(df, :, :), :id, :t, :v).v == [1.0, 1.0, 3.0]
end
