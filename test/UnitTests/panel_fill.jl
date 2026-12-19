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
    # ... and fill nothing between them
    @test isnothing(err)
    result = @test_logs (:warn, r"non unique"i) panel_fill(df_dup[[1, 2, 4], :], :id, :t, :v)
    @test result == DataFrame(id = 1, t = [1, 2, 2], v = [10, 20, 99])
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


@testset "panel_fill - edge cases" begin
    one_id(t, v; kwargs...) = panel_fill(DataFrame(id = 1, t = t, v = v), :id, :t, :v; kwargs...)

    # `gap` does not divide the spacing: the last point is kept ...
    @test one_id([1, 4], [0.0, 3.0], gap=2).t == [1, 3, 4]
    # ... and values depend on elapsed time, not on the number of rows
    @test same_panel(one_id([1, 6], [0.0, 5.0], gap=2, method=:linear),
        DataFrame(id = 1, t = [1, 3, 5, 6], v = [0.0, 2.0, 4.0, 5.0]))
    @test one_id([0, 7], [1, 2], gap=3, method=:nearest).v == [1, 1, 2, 2]
    @test one_id([0, 4], [1, 2], gap=2, method=:nearest).v == [1, 2, 2]         # tie
    @test one_id([1.0, 2.5], [0.0, 3.0], method=:linear).v ≈ [0.0, 2.0, 3.0]
    @test nrow(one_id([1, 3], [0.0, 1.0], gap=5)) == 2

    # no id has two rows
    df_single = DataFrame(id = [1, 2], t = [1, 3], v = [1.0, 2.0])
    @test isequal(panel_fill(df_single, :id, :t, :v), df_single)
    @test panel_fill(df_single, :id, :t, :v, flag=true).flag == [:original, :original]
    @test isequal(one_id(Int[], Float64[]), DataFrame(id = Int[], t = Int[], v = Float64[]))

    # distinct dates in the same period count as duplicates
    df_round = DataFrame(id = 1, t = [Date(2020, 1, 5), Date(2020, 1, 20), Date(2020, 4, 1)], v = 1.0:3.0)
    result = @test_logs((:warn, r"rounded"), (:warn, r"non unique"),
        panel_fill(df_round, :id, :t, :v, gap=Month(1)))
    @test result.t == [df_round.t[1:2]; Date(2020, 2, 1); Date(2020, 3, 1); df_round.t[3]]
    @test result.v == [1.0, 2.0, 2.0, 2.0, 3.0]
    @test result.t_rounded == [Date(2020, m, 1) for m in (1, 1, 2, 3, 4)]

    # the in-place version leaves its argument alone after an error
    df = DataFrame(id = [1, 1], t = [3, 1], v = ["c", "a"], flag = 1:2)
    df_before = copy(df)
    @test_throws r"not available" panel_fill!(df, :id, :t, :v, method=:bad)
    @test_throws r"needs numbers" panel_fill!(df, :id, :t, :v, method=:linear)
    @test_throws r"flag.*already exists" panel_fill!(df, :id, :t, :v, flag=true)
    @test_throws r"must be positive" panel_fill!(df, :id, :t, :v, gap=0)
    @test_throws r"must be positive" panel_fill!(df, :id, :t, :v, gap=-1)
    @test_throws r"must be different" panel_fill!(df, :id, :t, [:v, :t])
    @test isequal(df, df_before)

    # existing columns are kept, or refused if a new column needs the name
    df = DataFrame(id = 1, t = [1, 3], v = [1.0, 3.0], flag = ["keep", "me"], t_rounded = ["keep", "me"])
    result = panel_fill(df, :id, :t, :v)
    @test isequal(result.flag, ["keep", missing, "me"])
    @test isequal(result.t_rounded, ["keep", missing, "me"])
    df_round.t_rounded = 1:3
    @test_throws r"t_rounded already exists" panel_fill(df_round, :id, :t, :v, gap=Month(1))

    # any type of value can be carried, without conversion
    @test one_id([1, 3], ["A", "B"]).v == ["A", "A", "B"]
    @test one_id([1, 3], [Date(2020), Date(2021)], method=:forwards).v ==
        [Date(2020), Date(2021), Date(2021)]
    @test one_id([1, 2], [2^53 + 1, 2^53 + 3]).v == [2^53 + 1, 2^53 + 3]
    @test eltype(one_id([1, 3], [1, 2]).v) == Int
    # missing values are carried, and interpolation from them is missing
    @test isequal(one_id([1, 3, 5], [1, missing, 2]).v, [1, 1, missing, missing, 2])
    @test isequal(one_id([1, 3, 5], [1, missing, 2], method=:linear).v, [1, missing, missing, missing, 2])

    # time columns that allow missing; a missing time is an error
    dates = [Date(2020, 1, 1), Date(2020, 3, 1)]
    @test one_id(Vector{Union{Missing, Date}}(dates), [1.0, 3.0], gap=Month(1)).v == [1.0, 1.0, 3.0]
    @test_throws r"time variable is missing" one_id([dates; missing], 1:3, gap=Month(1))
    @test_throws r"time variable is missing" one_id([1, missing], 1:2)
    # dates need a period
    @test_throws r"do not match" one_id(dates, [1.0, 3.0])

    # small and unsigned integer times
    @test nrow(one_id(Int8[-100, 100], [0.0, 1.0])) == 201
    @test one_id(Int8[-100, 100], [0.0, 1.0], gap=50, method=:linear).v ≈ 0:0.25:1
    result = one_id(UInt8[250, 255], [0.0, 1.0], gap=2)
    @test result.t == [250, 252, 254, 255]
    @test eltype(result.t) == UInt8

    # views
    df = DataFrame(id = 1, t = [1, 3], v = [1.0, 3.0])
    @test panel_fill(view(df, :, :), :id, :t, :v).v == [1.0, 1.0, 3.0]
    @test nrow(df) == 2

    # large integer times
    for lo in (2^53 + 1, 2^54, typemax(Int) - 2)
        @test one_id([lo, lo + 2], [0.0, 6.0], method=:linear).v == [0.0, 3.0, 6.0]
        @test one_id([lo, lo + 2], [0.0, 6.0], method=:nearest).v == [0.0, 6.0, 6.0]
    end

    # :linear looks at the values when the column type is not specific enough
    @test one_id([1, 3], Union{Int, String}[1, 3], method=:linear).v == [1, 2, 3]
    @test_throws r"needs numbers" one_id([1, 3], Any["a", "b"], method=:linear)

    # a missing time is kept if its id has no other row
    df = DataFrame(id = [1, 1, 2], t = [1, 3, missing], v = 1:3)
    @test isequal(panel_fill(df, :id, :t, :v).t, [1, 2, 3, missing])
end


@testset "panel_fill - shared columns and metadata" begin
    # other tables with the same columns do not change, whether or not there are gaps
    for t in ([1, 3], [3, 1], [1, 2], [2, 1])
        df = DataFrame(id = 1, t = t, v = [10, 30])
        other = DataFrame(v = df.v, t = df.t, copycols=false)
        before = copy(other)
        panel_fill!(df, :id, :t, :v, flag=true)
        @test other == before
        @test issorted(df.t)
    end
    # two columns that are the same vector, and a column that cannot be resized
    df = DataFrame(id = 1, t = [3, 1], v = [30, 10])
    df[!, :w] = df.v
    df[!, :u] = view([1, 2, 3], 1:2)
    panel_fill!(df, :id, :t, [:v, :w, :u], flag=true)
    @test df.v == df.w == [10, 10, 30]
    @test df.u == [2, 2, 1]

    # values in the result are independent of the input
    df = DataFrame(id = 1, t = [1, 3], v = [1, 3], w = [[1], [3]])
    push!(panel_fill(df, :id, :t, :v).w[1], 9)
    @test df.w == [[1], [3]]

    # metadata survives
    metadata!(df, "source", "CRSP")
    metadata!(df, "caption", "prices", style=:note)
    colmetadata!(df, :v, "unit", "USD", style=:note)
    for method in (:backwards, :linear)
        result = panel_fill(df, :id, :t, :v, method=method)
        @test metadata(result, "caption") == "prices"
        @test colmetadata(result, :v, "unit") == "USD"
    end

    # sorted panels without gaps: same rows, also for :linear
    df = DataFrame(id = [1, 1, 2], t = [1, 2, 1], v = [1, 2, 3])
    @test panel_fill(df, :id, :t, :v) == df
    @test panel_fill(df, :id, :t, :v, method=:linear) == df
    @test eltype(panel_fill(df, :id, :t, :v, method=:linear).v) == Float64
end
