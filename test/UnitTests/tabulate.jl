@testset "Tabulate" begin

    # on existing dataset
    df = dropmissing(load_penguins())
    cols = :island

    # Test that function do not error on empty
    @test isnothing(tabulate(df[ df.island .== "Brehat", :], :sex))

    col_length = combine(groupby(df, cols), cols .=> length => :_N)
    sort!(col_length, cols)
    col_tab = tabulate(df, :island; out=:df);
    sort!(col_tab, cols)
    @test col_length._N == col_tab.freq

    # test the string output
    tab_buf = IOBuffer(tabulate(df, :island; out=:string))
    tab_string = String(take!(tab_buf))
    @test count(==('\n'), tab_string) == 5 # test number of lines expected
    first_line = split(tab_string, '\n', limit=2)[1]
    @test all(x -> contains(first_line, x), ["island", "Freq", "Percent", "Cum", "Hist."])

    tab_buf = IOBuffer(tabulate(df, :island; out=:string, skip_stat=:freq_hist))
    tab_string = String(take!(tab_buf))
    @test count(==('\n'), tab_string) == 5 # test number of lines expected
    first_line = split(tab_string, '\n', limit=2)[1]
    @test all(x -> contains(first_line, x), ["island", "Freq", "Percent", "Cum"])

    # test the nothing output
    tab_stdout = tabulate(df, :island, out=:stdout)
    @test typeof(tab_stdout) == Nothing
    tab_stdout = stdout_string() do # had to request a convenient package for this one...
        tabulate(df, :island, out=:stdout)
    end
    @test count(==('\n'), tab_stdout) == 5 # test number of lines expected
    first_line = split(tab_stdout, '\n', limit=2)[1]
    @test all(x -> contains(first_line, x), ["island", "Freq", "Percent", "Cum", "Hist."])

    # test the type columns get properly passed
    @test contains(tabulate(df, [:island, :species], group_type = [:type, :value], out=:string),
                   "island_typeof")
    @test contains(tabulate(df, [:island, :species], group_type = [:value, :type], out=:string),
                   "species_typeof")

    # test the twoway ad wide tabulate
    df_twoway = tabulate(df, [:island, :species], format_tbl=:wide, out=:df);
    @test names(df_twoway) == ["-", "Adelie", "Gentoo", "Chinstrap", "Total by island"]
    @test nrow(df_twoway) == 4
    df_twoway = tabulate(df, [:sex, :island, :species], format_tbl=:wide, out=:df);
    @test names(df_twoway) == ["-", "--", "Adelie", "Gentoo", "Chinstrap", "Total by sex, island"]
    @test nrow(df_twoway) == 7

    # on a specific dataset (see issue #1)
    df = DataFrame(x = [1, 2, 5, "NA", missing], y = ["a", "c", "b", "e", "d"])
    df_tab = tabulate(df, :x, reorder_cols=true, out=:df)
    @test isequal(df_tab.x, df.x)

    # test the group type options
    df = DataFrame(x = [1, 2, 2, "NA", missing], y = ["c", "c", "b", "z", "d"])
    @test isequal(
        tabulate(df, [:x, :y], out=:df).y,
        sort(df.y))
    @test nrow(tabulate(df, [:x, :y], group_type = :value, out=:df)) == 5
    @test nrow(tabulate(df, [:x, :y], group_type = :type, out=:df)) == 3
    @test nrow(tabulate(df, [:x, :y], group_type = [:type, :value], out=:df)) == 4
    @test nrow(tabulate(df, [:x, :y], group_type = [:value, :type], out=:df)) == 4

end


@testset "Tabulate - wide format pct" begin
    df = dropmissing(load_penguins())

    # wide format with format_stat=:pct returns a DataFrame
    df_pct = tabulate(df, [:island, :species], format_tbl=:wide, format_stat=:pct, out=:df)
    @test df_pct isa DataFrame
    @test nrow(df_pct) == 3
    # pct columns should not have a totals column (unlike freq)
    @test !any(contains.(names(df_pct), "Total"))

    # wide format pct as string output
    pt = tabulate(df, [:island, :species], format_tbl=:wide, format_stat=:pct, out=:string)
    @test pt isa String
    @test length(pt) > 0

    # wide format pct stdout returns nothing
    result = tabulate(df, [:island, :species], format_tbl=:wide, format_stat=:pct, out=:stdout)
    @test isnothing(result)
end


@testset "Tabulate - wide format string output" begin
    df = dropmissing(load_penguins())

    # wide freq as string
    pt = tabulate(df, [:island, :species], format_tbl=:wide, out=:string)
    @test pt isa String
    @test contains(pt, "Adelie")
    @test contains(pt, "Gentoo")
    @test contains(pt, "Chinstrap")

    # 3-column wide as string
    pt = tabulate(df, [:sex, :island, :species], format_tbl=:wide, out=:string)
    @test pt isa String
    @test contains(pt, "Adelie")
end


@testset "Tabulate - missing values" begin
    # DataFrame with missing values in the tabulated column
    df = DataFrame(x = [1, 2, missing, 1, missing, 3])
    df_tab = tabulate(df, :x, out=:df)
    @test nrow(df_tab) == 4  # 1, 2, 3, missing
    @test sum(df_tab.freq) == 6
    @test :freq in propertynames(df_tab)
    @test :pct in propertynames(df_tab)
    @test :cum in propertynames(df_tab)

    # string output with missing values should not error
    pt = tabulate(df, :x, out=:string)
    @test pt isa String
    @test contains(pt, "missing")

    # two-column with missing
    df = DataFrame(x = ["a", "b", missing, "a"], y = [1, 2, 3, missing])
    df_tab = tabulate(df, [:x, :y], out=:df)
    @test nrow(df_tab) == 4
    @test sum(df_tab.freq) == 4
end


@testset "Tabulate - skip_stat vector" begin
    df = dropmissing(load_penguins())

    # skip multiple stats
    pt = tabulate(df, :island, out=:string, skip_stat=[:freq_hist, :cum])
    first_line = split(pt, '\n', limit=2)[1]
    @test contains(first_line, "Freq")
    @test contains(first_line, "Percent")
    @test !contains(first_line, "Cum")
    @test !contains(first_line, "Hist")

    # skip just freq
    pt = tabulate(df, :island, out=:string, skip_stat=:freq)
    first_line = split(pt, '\n', limit=2)[1]
    @test !contains(first_line, "Freq.")
    @test contains(first_line, "Percent")
end


@testset "Tabulate - single row DataFrame" begin
    df = DataFrame(x = ["only_value"])
    df_tab = tabulate(df, :x, out=:df)
    @test nrow(df_tab) == 1
    @test df_tab.freq[1] == 1
    @test df_tab.cum[1] == 100
end


@testset "Tabulate - reorder_cols=false" begin
    df = DataFrame(x = ["c", "a", "b", "a", "c", "c"])
    df_tab = tabulate(df, :x, reorder_cols=false, out=:df)
    # without reordering, original groupby order is preserved
    @test nrow(df_tab) == 3
    @test sum(df_tab.freq) == 6
end


@testset "Tabulate - invalid format_stat in wide" begin
    df = dropmissing(load_penguins())
    @test_throws Exception tabulate(df, [:island, :species],
        format_tbl=:wide, format_stat=:invalid, out=:df)
end


# --------------------------------------------------------------------------------------------------
@testset "Tabulate - exact long table" begin
    df = DataFrame(x = ["b", "a", "b", "b"], y = ["u", "u", "v", "v"])
    df_copy = copy(df)

    tab = tabulate_df(df, :x)
    @test names(tab) == ["x", "freq", "pct", "cum", "freq_hist"]
    @test tab.x == ["a", "b"]
    @test tab.freq == [1, 3]
    @test tab.pct == [25.0, 75.0]
    @test tab.cum == [25, 100]

    # a one-element vector of columns is the same as a symbol
    @test isequal(tabulate_df(df, [:x]), tab)

    tab = tabulate_df(df, [:x, :y])
    @test select(tab, :x, :y, :freq, :pct, :cum) == DataFrame(
        x = ["a", "b", "b"], y = ["u", "u", "v"], freq = [1, 1, 2],
        pct = [25.0, 25.0, 50.0], cum = [25, 50, 100])
    # column order follows the request
    tab = tabulate_df(df, [:y, :x])
    @test select(tab, 1:3) == DataFrame(y = ["u", "u", "v"], x = ["a", "b", "b"], freq = [1, 1, 2])

    # without sorting, rows are in order of appearance and `cum` follows them
    tab = tabulate_df(df, :x, reorder_cols=false)
    @test tab.x == ["b", "a"]
    @test tab.freq == [3, 1]
    @test tab.cum == [75, 100]

    # missing values come last
    @test isequal(tabulate_df(DataFrame(x = [3, 1, missing, 2]), :x).x, [1, 2, 3, missing])
    @test isequal(tabulate_df(DataFrame(x = [3.0, missing, 1.0]), :x).x, [1.0, 3.0, missing])

    # works on views and does not modify the input
    @test tabulate_df(view(df, 1:2, :), :x).freq == [1, 1]
    @test df == df_copy
end


@testset "Tabulate - group by type" begin
    df = DataFrame(x = Any[1, 2, "NA", missing], y = ["c", "c", "b", "c"])

    tab = tabulate_df(df, :x, group_type=:type)
    @test names(tab)[1:2] == ["x_typeof", "freq"]
    @test Dict(tab.x_typeof .=> tab.freq) == Dict(Int => 2, String => 1, Missing => 1)

    tab = tabulate_df(df, [:x, :y], group_type=:type)
    @test names(tab)[1:3] == ["x_typeof", "y_typeof", "freq"]
    @test all(==(String), tab.y_typeof)

    tab = tabulate_df(df, [:x, :y], group_type=[:value, :type])
    @test names(tab)[1:3] == ["x", "y_typeof", "freq"]
    @test tab.freq == [1, 1, 1, 1]

    tab = tabulate_df(df, [:x], group_type=[:type])
    @test Dict(tab.x_typeof .=> tab.freq) == Dict(Int => 2, String => 1, Missing => 1)

    # invalid choices
    @test_throws r"group_type input must specify" tabulate(df, :x, group_type=:bad)
    @test_throws r"group_type input must specify" tabulate(df, [:x, :y], group_type=[:value, :bad])
    @test_throws r"must be the same size" tabulate(df, [:x, :y], group_type=[:value])
end


@testset "Tabulate - format_tbl" begin
    df = DataFrame(x = ["b", "a", "b", "b"], y = ["u", "u", "v", "v"])

    # with one column, an unknown format falls back to long
    result = @test_logs (:warn, "Converting format_tbl to :long") tabulate(df, :x, format_tbl=:bad, out=:string)
    @test result == tabulate(df, :x, out=:string)
    # with several, it is an error
    @test_throws r"must be :long or :wide" tabulate(df, [:x, :y], format_tbl=:bad)

    # empty input warns
    @test_logs (:warn, r"empty") tabulate(df[1:0, :], :x)
end


@testset "Tabulate - rendered long table" begin
    df = DataFrame(x = ["b", "a", "b", "b"], y = ["u", "u", "v", "v"])
    full, third = "█"^23 * "▉", "█"^8

    text = tabulate(df, :x, out=:string)
    @test table_cells(text) == [["x", "Freq.", "Percent", "Cum", "Hist."],
                                ["a", "1", "25.0", "25", third],
                                ["b", "3", "75.0", "100", full]]
    @test table_cells(stdout_string(() -> tabulate(df, :x))) == table_cells(text)

    # dropped statistics: every remaining header still sits above its own numbers
    @test table_cells(tabulate(df, [:x, :y], out=:string, skip_stat=[:pct, :freq_hist])) ==
        [["x", "y", "Freq.", "Cum"], ["a", "u", "1", "25"], ["b", "u", "1", "50"], ["b", "v", "2", "100"]]
    @test table_cells(tabulate(df, :x, out=:string, skip_stat=:freq)) ==
        [["x", "Percent", "Cum", "Hist."], ["a", "25.0", "25", third], ["b", "75.0", "100", full]]
end


@testset "Tabulate - exact wide table" begin
    df = DataFrame(x = ["b", "a", "b", "b"], y = ["u", "u", "v", "v"], z = [1, 1, 1, 2])

    # combinations that do not occur are missing; totals are sums of counts
    tab = tabulate_df(df, [:x, :y], format_tbl=:wide)
    @test isequal(tab, DataFrame("-" => ["a", "b", "Total by y"], "u" => [1, 1, 2],
                                 "v" => [missing, 2, 2], "Total by x" => [1, 3, 4]))
    @test table_cells(tabulate(df, [:x, :y], format_tbl=:wide, out=:string)) == [
        ["-", "u", "v", "Total", "by", "x"],
        ["a", "1", "missing", "1"],
        ["b", "1", "2", "3"],
        ["Total", "by", "y", "2", "2", "4"]]

    # two row variables
    tab = tabulate_df(df, [:x, :z, :y], format_tbl=:wide)
    @test isequal(tab, DataFrame("-" => ["a", "b", "b", "Total by y"], "--" => [1, 1, 2, "-"],
                                 "u" => [1, 1, missing, 2], "v" => [missing, 1, 1, 2],
                                 "Total by x, z" => [1, 2, 1, 4]))

    # percentages are shares of the whole table, without totals
    tab = tabulate_df(df, [:x, :y], format_tbl=:wide, format_stat=:pct)
    @test isequal(tab, DataFrame(x = ["a", "b"], u = [25.0, 25.0], v = [missing, 50.0]))
    @test table_cells(tabulate(df, [:x, :y], format_tbl=:wide, format_stat=:pct, out=:string)) ==
        [["x", "u", "v"], ["a", "25.0", "missing"], ["b", "25.0", "50.0"]]

    # stdout gives the same cells and returns nothing
    @test table_cells(stdout_string(() -> tabulate(df, [:x, :y], format_tbl=:wide))) ==
        table_cells(tabulate(df, [:x, :y], format_tbl=:wide, out=:string))
    @test isnothing(redirect_stdout(() -> tabulate(df, [:x, :y], format_tbl=:wide), devnull))

    # a missing value in the column variable gets its own column
    df_m = DataFrame(x = ["a", "b"], y = ["u", missing])
    tab = tabulate_df(df_m, [:x, :y], format_tbl=:wide)
    @test isequal(tab[:, "missing"], [missing, 1, 1])

    @test_throws r"format_stat must be :freq or :pct, got :cum" tabulate(df, [:x, :y], format_tbl=:wide, format_stat=:cum)
end


@testset "Tabulate - histogram and colours" begin
    # widest bar is one eighth short of the width
    @test BazerData.text_histogram([1, 2, 4], width=2) == ["▌ ", "█ ", "█▉"]
    @test BazerData.text_histogram([0, 8], width=1) == [" ", "▉"]
    @test BazerData.text_histogram([0, 0], width=3) == ["   ", "   "]
    @test all(==(12), length.(BazerData.text_histogram(0:5)))

    # gradient: applies to one column, runs over (0, scale), grey for missing
    data = Any["a" 0; "b" 10; "c" missing]
    h = BazerData.hl_custom_gradient(cols=2, colorscheme=:Greens_9, scale=10)
    @test h.f(data, 1, 2)
    @test !h.f(data, 1, 1)
    rgb(c) = round.(Int, 255 .* (c.r, c.g, c.b))
    scheme = BazerData.colorschemes[:Greens_9]
    crayon(i) = h.fd(h, data, i, 2)
    @test crayon(1) == BazerData.Crayon(foreground=rgb(scheme[1]))
    @test crayon(2) == BazerData.Crayon(foreground=rgb(scheme[end]))
    @test crayon(3) == BazerData.Crayon(foreground=(128, 128, 128))
end


@testset "Tabulate - edge cases" begin
    # mixed grouping: columns are in the order asked for, under their own header
    df = DataFrame(a = Any[1, "X", 1], b = ["red", "blue", "red"])
    cells = table_cells(tabulate(df, [:a, :b], group_type=[:type, :value], out=:string))
    @test cells[1][1:3] == ["a_typeof", "b", "Freq."]
    @test [row[1:3] for row in cells[2:3]] == [["String", "blue", "1"], ["Int64", "red", "2"]]
    tab = tabulate_df(df, [:a, :b], group_type=[:type, :value])
    @test names(tab)[1:2] == ["a_typeof", "b"]
    @test tab.a_typeof == [String, Int]
    # the same column by type and by value
    tab = tabulate_df(df, [:b, :b], group_type=[:type, :value])
    @test names(tab)[1:2] == ["b_typeof", "b"]

    # columns named like a computed statistic
    for name in [:freq, :pct, :cum, :freq_hist]
        df = DataFrame(name => ["A", "B", "B"])
        @test table_cells(tabulate(df, name, out=:string))[2:3] ==
            [["A", "1", "33.3", "33", "█"^12], ["B", "2", "66.7", "100", "█"^23 * "▉"]]
        tab = tabulate_df(df, name)
        @test tab[!, name] == ["A", "B"]
        @test Symbol(name, "_1") in propertynames(tab)
    end
    @test tabulate_df(DataFrame(freq = [1, 1], freq_1 = [1, 1]), [:freq, :freq_1]).freq_1_1 == [2]
    @test first.(table_cells(tabulate(DataFrame(cum = ["A", "B"]), :cum, out=:string,
                                      skip_stat=:cum))) == ["cum", "A", "B"]
    @test tabulate_df(DataFrame(freq = [1, 1, 2], y = ["u", "v", "v"]), [:freq, :y],
                      format_tbl=:wide)[:, "v"] == [1, 1, 2]
    # a column whose real name ends in _typeof
    @test tabulate_df(DataFrame(x_typeof = [1, 2], y = [1, 2]), [:x_typeof, :y]).freq == [1, 1]
    # wide format when a value equals the name of a row variable, or a label of the table
    df = DataFrame(x = [1, 2], y = ["x", "-"])
    @test nrow(tabulate_df(df, [:x, :y], format_tbl=:wide)) == 3
    @test table_cells(tabulate(df, [:x, :y], format_tbl=:wide, out=:string))[1][1:3] == ["-", "x", "-"]
    @test names(tabulate_df(df, [:x, :y], format_tbl=:wide, format_stat=:pct)) == ["x", "x_1", "-"]

    @test nrow(tabulate_df(DataFrame("x" => [1, 2], "r:x" => [1, 2]), [:x, Symbol("r:x")],
                           format_tbl=:wide)) == 3

    # no column: one group with every row
    @test tabulate_df(DataFrame(x = [1, 2]), Symbol[]).freq == [2]
    # values that cannot be compared stay in order of appearance, next to others that are sorted
    df = DataFrame(x = [("b",), (1,), missing], y = ["u", "u", "t"])
    @test isequal(tabulate_df(df, :x).x, df.x)
    @test isequal(tabulate_df(df, [:x, :y]).y, ["t", "u", "u"])

    # text columns are sorted when they have missing values, like numbers
    @test isequal(tabulate_df(DataFrame(x = ["c", "a", missing, "b"]), :x).x, ["a", "b", "c", missing])
    @test isequal(tabulate_df(DataFrame(x = [missing, missing]), :x).freq, [2])
    # ... also next to another column
    tab = tabulate_df(DataFrame(x = [3, 5, 2, missing], y = ["u", "v", "v", "w"]), [:x, :y])
    @test isequal(tab.x, [2, 3, 5, missing])

    # one column: wide falls back to long, and group_type can be a vector
    df = DataFrame(x = ["b", "a", "b", "b"])
    result = @test_logs (:warn, "Converting format_tbl to :long") tabulate_df(df, :x, format_tbl=:wide)
    @test result == tabulate_df(df, :x)
    @test tabulate_df(df, :x, group_type=[:type]) == tabulate_df(df, :x, group_type=:type)
    @test_throws r"out must be" tabulate(df, :x, out=:typo)
end
