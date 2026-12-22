@testset "Time Shift" begin


# --------------------------------------------------------------------------------------------------
    df1 = DataFrame(        # missing t=2 for id=1
        id = ["a","a","b","b","c","c","c"],
        t  = [1,3,8,9,1,2,4],
        v1  = [1,1,1,6,6,0,0],
        v2  = [1,2,3,6,6,4,5],
        v3  = [1,5,4,6,6,15,12.25])

    df2 = DataFrame(        # missing t=2 for id=1
        id = ["a","a", "b","b", "c","c","c", "d","d","d","d"],
        t  = [Date(1990, 1, 1), Date(1990, 4, 1), Date(1990, 8, 1), Date(1990, 9, 1),
              Date(1990, 1, 1), Date(1990, 2, 1), Date(1990, 4, 1),
              Date(1999, 11, 10), Date(1999, 12, 21), Date(2000, 2, 5), Date(2000, 4, 1)],
        v1 = [1,1, 1,6, 6,0,0, 1,4,11,13],
        v2 = [1,2,3,6,6,4,5, 1,2,3,4],
        v3 = [1,5,4,6,6,15,12.25, 21,22.5,17.2,1])

    # --- test for df1
    @testset "DF1" begin
        sort!(df1, [:id, :t])
        transform!(groupby(df1, :id), [:t, :v2] => ( (d, x) -> tlag(x, d)) => :v2_lag)
        @test isequal(df1.v2_lag, [missing, missing, missing, 3, missing, 6, missing])
    end

    # --- test  for df2 multiple variables
    @testset "DF2" begin
        sort!(df2, [:id, :t])
        transform!(
            groupby(df2, :id),
            [:t, :v1] =>
                ((t, v1) -> (; v1_lag_day = tlag(v1, t; verbose=true),
                               v1_lag_mth = tlag(v1, t; n=Month(1), verbose=true) ) ) =>
                [:v1_lag_day, :v1_lag_mth])

        @test all(ismissing.(df2.v1_lag_day))
        @test isequal(df2.v1_lag_mth,
            [missing, missing, missing, 1, missing, 6, missing, missing, missing, missing, missing ])

    end
# --------------------------------------------------------------------------------------------------


# --------------------------------------------------------------------------------------------------
    @testset "General tests" begin

    # --- test large datasets
    function generate_test_data(;size=50_000, gap_probability=0.1, seed=123)
        Random.seed!(seed)

        # Start date and initialize arrays
        start_date = Date(2020, 1, 1)
        dates = Vector{Date}()
        x_values = Vector{Float64}()

        # Generate dates with some gaps and corresponding x values
        current_date = start_date
        for i in 1:size
            # Add current date and value
            push!(dates, current_date)
            push!(x_values, sin(i/100) + 0.1*randn()) # Some noisy sine wave pattern

            # Decide whether to introduce a gap (skip 1-5 days)
            if rand() < gap_probability
                gap_size = rand(1:5)
                current_date += Day(gap_size + 1)
            else
                # Normal increment
                current_date += Day(1)
            end
        end

        # Create DataFrame
        df = DataFrame(date=dates, x=x_values)
        return df
    end

    tiny_df  = generate_test_data(size=50, gap_probability=0.05);
    small_df = generate_test_data(size=5_000, gap_probability=0.1);
    large_df = generate_test_data(size=1_000_000, gap_probability=0.1);

    @time transform!(small_df, [:x, :date] => ( (x, d) -> tlag(x, d)) => :x_lag)

    @time transform!(large_df, [:x, :date] => ( (x, d) -> tlag(x, d)) => :x_lag_day);
    @time transform!(large_df, [:x, :date] => ( (x, d) -> tlag(x, d, n=Month(1))) => :x_lag_mth);
    @time transform!(large_df, [:x, :date] => ( (x, d) -> tlag(x, d, n=Year(1))) => :x_lag_yr);

    transform!(large_df, :date => ByRow(year) => :datey)
    @test_throws r"time vector not sorted"i transform!(large_df,
        [:x, :datey] => ( (x, d) -> tlag(x, d, n=1)) => :x_lag_datey);

    # the random draws differ across Julia versions: count the expected lags from the dates
    # instead of hard-coding them (a lag exists when the date one period back is present)
    n_lagged(d, n) = (s = Set(d); count(t -> (t - n) in s, d))
    @test nrow(subset(small_df, :x_lag => ByRow(!ismissing))) == n_lagged(small_df.date, Day(1))
    @test nrow(subset(large_df, :x_lag_day => ByRow(!ismissing))) == n_lagged(large_df.date, Day(1))
    @test nrow(subset(large_df, :x_lag_mth => ByRow(!ismissing))) == n_lagged(large_df.date, Month(1))
    @test nrow(subset(large_df, :x_lag_yr => ByRow(!ismissing))) == n_lagged(large_df.date, Year(1))

    @time transform!(tiny_df, [:x, :date] => ( (x, d) -> tlead(x, d)) => :x_lead)
    @time transform!(tiny_df, [:x_lead, :date] => ( (x, d) -> tlag(x, d)) => :x_lead_lag)
    @test dropmissing(tiny_df) |> (df -> df.x == df.x_lead_lag)  # lead lag reverts back up to destroyed information

    @time transform!(tiny_df, [:x, :date] => ( (x, d) -> tlead(x, d, n=Day(2)) ) => :x_lead2)
    @time transform!(tiny_df, [:x_lead2, :date] => ( (x, d) -> tlag(tlag(x, d), d) ) => :x_lead2_lag2)
    @test dropmissing(tiny_df) |> (df -> df.x == df.x_lead2_lag2)  # lead lag reverts back up to destroyed information


    end # of "General tests"
# --------------------------------------------------------------------------------------------------


# --------------------------------------------------------------------------------------------------
    @testset "From Panelshift.jl" begin

    import PanelShift

    # note the api for this package differs slightly ...
    # PanelShift.tlag(time_variable, x)
    # BazelData.tlag(x, time_variable)

    x_shift = tlag([4, 5, 6], [1, 2, 3])
    @test isequal(PanelShift.tlag([1;2;3], [4;5;6], 1), x_shift)
    @test isequal(x_shift, [missing, 4, 5])

    x_shift = tlead([4, 5, 6], [1, 2, 3])
    @test isequal(PanelShift.tlead([1;2;3], [4;5;6], 1), x_shift)
    @test isequal(x_shift, [5; 6; missing])

    x_shift = tlag([4;5;6], [1;2;3], n=2)
    @test isequal(PanelShift.tlag([1;2;3], [4;5;6], 2), x_shift)
    @test isequal(x_shift, [missing;missing;4])

    x_shift = tlead([4;5;6], [1;2;3], n=2)
    @test isequal(PanelShift.tlead([1;2;3], [4;5;6], 2), x_shift)
    @test isequal(x_shift, [6; missing; missing])

    # unit-length vector
    x_shift = tlag([1], [1])
    @test isequal(PanelShift.tlag([1], [1]), x_shift)    #[missing;])
    @test isequal(x_shift, [missing])

    x_shift = tlead([1], [1])
    @test isequal(PanelShift.tlead([1], [1]), x_shift)
    @test isequal(x_shift, [missing])

    # --
    x_shift = tlag([1;2;3;4;5], [1;3;5;6;7], n=2)
    @test isequal(PanelShift.tlag([1;3;5;6;7], [1;2;3;4;5], 2), x_shift)
    @test isequal(x_shift, [missing; 1; 2; missing; 3])

    x_shift = tlag(float.([1;2;3;4;5]), [1;3;5;6;7], n=2)
    @test isequal(PanelShift.tlag(float.([1;3;5;6;7]), [1;2;3;4;5], 2), x_shift)
    @test isequal(x_shift, [missing; 1; 2; missing; 3])

    # non-numeric x and unequal gaps
    x_shift = tlag([:apple; :orange; :banana; :pineapple; :strawberry], [1;2;4;7;11], n=1)
    @test isequal(PanelShift.tlag([1;2;4;7;11], [:apple; :orange; :banana; :pineapple; :strawberry], 1), x_shift)
    @test isequal(x_shift, [missing; :apple; missing; missing; missing])

    x_shift = tlag([:apple; :orange; :banana; :pineapple; :strawberry], [1;2;4;7;11], n=2)
    @test isequal(PanelShift.tlag([1;2;4;7;11], [:apple; :orange; :banana; :pineapple; :strawberry], 2), x_shift)
    @test isequal(x_shift, [missing; missing; :orange; missing; missing])

    x_shift = tlag([:apple; :orange; :banana; :pineapple; :strawberry], [1;2;4;7;11], n=3)
    @test isequal(PanelShift.tlag([1;2;4;7;11], [:apple; :orange; :banana; :pineapple; :strawberry], 3), x_shift)
    @test isequal(x_shift, [missing; missing; :apple; :banana; missing])


    x_shift = tlag([:apple; :orange; :banana; :pineapple; :strawberry], [1;2;4;7;11], n=4)
    @test isequal(PanelShift.tlag([1;2;4;7;11], [:apple; :orange; :banana; :pineapple; :strawberry], 4), x_shift)
    @test isequal(x_shift, [missing; missing; missing; missing; :pineapple])

    x_shift = tlead([:apple; :orange; :banana; :pineapple; :strawberry], [1;2;4;7;11], n=4)
    @test isequal(PanelShift.tlead([1;2;4;7;11], [:apple; :orange; :banana; :pineapple; :strawberry], 4), x_shift)
    @test isequal(x_shift, [missing; missing; missing; :strawberry; missing])

    # indexed by dates
    x_shift = tlag([1,2,3], [Date(2000,1,1), Date(2000, 1,2), Date(2000,1, 4)], n=Day(1))
    @test isequal(PanelShift.tlag([Date(2000,1,1), Date(2000, 1,2), Date(2000,1, 4)], [1,2,3], Day(1)), x_shift)
    @test isequal(x_shift, [missing; 1; missing])

    x_shift = tlag([1,2,3], [Date(2000,1,1), Date(2000, 1,2), Date(2000,1, 4)], n=Day(2))
    @test isequal(PanelShift.tlag([Date(2000,1,1), Date(2000, 1,2), Date(2000,1, 4)], [1,2,3], Day(2)), x_shift)
    @test isequal(x_shift, [missing; missing; 2])

    # test shift
    x_shift = tshift([1;2;3], [1;2;3], n=-1)
    @test isequal(PanelShift.tshift([1;2;3], [1;2;3], -1), x_shift)
    @test isequal(x_shift, tlead([1;2;3], [1;2;3], n=1))

    x_shift = tshift([1;2;3], [1;2;3], n=1)
    @test isequal(PanelShift.tshift([1;2;3], [1;2;3], 1), x_shift)
    @test isequal(x_shift, tlag([1;2;3], [1;2;3], n=1))

    # safeguards for tlag
    @test_throws r"time vector not sorted"i tlag([1, 2, 3], [1, 2, 2])
    @test_throws r"value and time vector"i tlag([1, 2], [1, 2, 3])
    @test_throws r"shift value"i tlag([1, 2, 3], [1, 2, 3], n=0)

    end
# --------------------------------------------------------------------------------------------------


# --------------------------------------------------------------------------------------------------
    @testset "tlead error paths" begin
        # unsorted time vector
        @test_throws r"time vector not sorted"i tlead([1, 2, 3], [3, 1, 2])

        # mismatched lengths
        @test_throws r"value and time vector"i tlead([1, 2], [1, 2, 3])

        # zero shift
        @test_throws r"shift value"i tlead([1, 2, 3], [1, 2, 3], n=0)
    end
# --------------------------------------------------------------------------------------------------


# --------------------------------------------------------------------------------------------------
    @testset "tshift edge cases" begin
        # tshift with n=nothing should warn and default to lag
        result = @test_logs (:warn, r"shift not specified"i) tshift([1, 2, 3], [1, 2, 3])
        @test isequal(result, tlag([1, 2, 3], [1, 2, 3]))

        # tshift with Date vectors
        dates = [Date(2020, 1, 1), Date(2020, 1, 2), Date(2020, 1, 3)]
        result = tshift([10, 20, 30], dates, n=Day(1))
        @test isequal(result, tlag([10, 20, 30], dates, n=Day(1)))

        result = tshift([10, 20, 30], dates, n=Day(-1))
        @test isequal(result, tlead([10, 20, 30], dates, n=Day(1)))
    end
# --------------------------------------------------------------------------------------------------


end


# --------------------------------------------------------------------------------------------------
# Slow reference: look every target time up in the time vector
function lookup_shift(x, t, n)
    targets = t .+ n
    return [(j = findfirst(==(target), t); isnothing(j) ? missing : x[j]) for target in targets]
end

@testset "Time Shift - date periods" begin
    x = [1, 2, 3, 4]
    for (n, t) in [
            Month(1)   => [Date(2019, 12, 1), Date(2020, 1, 1), Date(2020, 3, 1), Date(2020, 4, 1)],
            Month(2)   => [Date(2019, 11, 1), Date(2020, 1, 1), Date(2020, 4, 1), Date(2020, 6, 1)],
            Quarter(1) => [Date(2019, 10, 1), Date(2020, 1, 1), Date(2020, 7, 1), Date(2020, 10, 1)],
            Year(1)    => [Date(2018), Date(2019), Date(2021), Date(2022)],
            Week(1)    => [Date(2019, 12, 25), Date(2020, 1, 1), Date(2020, 1, 15), Date(2020, 1, 22)],
            Day(1)     => [Date(2019, 12, 31), Date(2020, 1, 1), Date(2020, 2, 29), Date(2020, 3, 1)]]
        # a gap in the middle breaks the link between the second and third rows
        @test isequal(tlag(x, t, n=n), [missing, 1, missing, 3])
        @test isequal(tlead(x, t, n=n), [2, missing, 4, missing])
        @test isequal(tshift(x, t, n=n), [missing, 1, missing, 3])
        @test isequal(tshift(x, t, n=-n), [2, missing, 4, missing])
    end

    # lead beyond the last date, and several steps at once
    t = collect(Date(2020, 1, 1):Month(1):Date(2020, 6, 1))
    @test isequal(tlead(1:6, t, n=Month(4)), [5, 6, missing, missing, missing, missing])
    @test isequal(tlag(1:6, t, n=Month(4)), [missing, missing, missing, missing, 1, 2])
    @test all(ismissing, tlead(1:6, t, n=Year(1)))
    @test all(ismissing, tlag(1:6, t, n=Year(1)))
end


@testset "Time Shift - against a lookup" begin
    rng = Xoshiro(1)
    # first-of-period dates only: what a month before the 31st means is a separate question
    for (n, step, start) in [(1, 1, 0), (3, 1, -20), (Day(1), Day(1), Date(2020, 2, 1)),
                             (Week(1), Day(1), Date(2020, 2, 1)), (Month(1), Month(1), Date(2019, 3, 1)),
                             (Month(5), Month(1), Date(2019, 3, 1)), (Quarter(1), Month(1), Date(2019, 3, 1)),
                             (Year(1), Month(1), Date(2019, 3, 1)), (Millisecond(3), Millisecond(1), DateTime(2020))]
        for _ in 1:20
            keep = findall(rand(rng, 40) .< 0.6)
            isempty(keep) && continue
            t = [start + k * step for k in keep]
            x = rand(rng, length(t))
            @test isequal(tlag(x, t, n=n), lookup_shift(x, t, -n))
            @test isequal(tlead(x, t, n=n), lookup_shift(x, t, n))
        end
    end
end


@testset "Time Shift - types and grouped use" begin
    # DateTime and Float64 times; the default gap is one unit of the difference type
    t = DateTime(2020) .+ Hour.([0, 1, 3])
    @test isequal(tlag([1, 2, 3], t, n=Millisecond(Hour(1))), [missing, 1, missing])
    @test isequal(tlead([1, 2, 3], t, n=Millisecond(Hour(2))), [missing, 3, missing])
    @test isequal(tlag([1, 2, 3], [1.0, 2.0, 4.0]), [missing, 1, missing])
    @test isequal(tlead([1, 2, 3], [0.5, 1.0, 2.0], n=0.5), [2, missing, missing])
    @test isequal(tlag([1, 2, 3], Int32[1, 2, 4]), [missing, 1, missing])
    @test isequal(tlag([1, 2], Union{Missing, Date}[Date(2020, 1, 1), Date(2020, 1, 2)]), [missing, 1])

    # element type of the result, missing and text values, input untouched
    x = [1.5, missing, 2.5, 3.5]
    result = tlag(x, 1:4)
    @test isequal(result, [missing, 1.5, missing, 2.5])
    @test eltype(result) == Union{Missing, Float64}
    @test isequal(x, [1.5, missing, 2.5, 3.5])
    @test eltype(tlead([1, 2], [1, 2])) == Union{Missing, Int}
    @test isequal(tlead(["a", "b", "c"], [1, 2, 4]), ["b", missing, missing])

    # empty input
    @test isempty(tlag(Float64[], Int[]))
    @test eltype(tlag(Float64[], Int[])) == Union{Missing, Float64}
    @test isempty(tlead(Float64[], Date[]))
    @test eltype(tlead(Float64[], Date[])) == Union{Missing, Float64}

    # by group, with ids interleaved
    df = DataFrame(id = [1, 2, 1, 2, 1, 2], v = 1:6,
                   t = [Date(2020, 1, 1), Date(2020, 1, 1), Date(2020, 2, 1),
                        Date(2020, 3, 1), Date(2020, 3, 1), Date(2020, 4, 1)])
    transform!(groupby(df, :id), [:v, :t] => ((v, t) -> tlag(v, t, n=Month(1))) => :lag,
                                 [:v, :t] => ((v, t) -> tlead(v, t, n=Month(1))) => :lead)
    @test isequal(df.lag, [missing, missing, 1, missing, 3, 4])
    @test isequal(df.lead, [3, missing, 5, 6, missing, missing])
end


@testset "Time Shift - checks and messages" begin
    dates = [Date(2020, 1, 1), Date(2020, 1, 2)]
    for shift in (tlag, tlead)
        @test_throws r"Time gap type does not match" shift([1, 2], [1, 2], n=1.0)
        @test_throws r"Time gap type does not match" shift([1, 2], [1, 2], n=Day(1))
        @test_throws r"shift value has to be positive" shift([1, 2], [1, 2], n=-1)
        @test_throws r"shift value has to be positive" shift([1, 2], dates, n=Day(0))
        @test_throws r"shift value has to be positive" shift([1, 2], dates, n=Month(-1))
        @test_throws r"time vector not sorted" shift([1, 2], reverse(dates), n=Month(1))
        @test_throws r"time vector not sorted" shift([1, 2], dates[[1, 1]])
        @test_throws r"different lengths" shift([1, 2, 3], dates)

        @test_logs (:info, r"Default gap inferred ... 1$") shift([1, 2], [1, 2], verbose=true)
        @test_logs (:info, r"Default date gap inferred ... 1 day$") shift([1, 2], dates, verbose=true)
        @test_logs (:info, r"No checks on increment") shift([1, 2], dates, n=Day(1), verbose=true)
        @test_logs shift([1, 2], dates)

        # the order check can be switched off
        @test isequal(shift([1, 2], [1, 2], checksorted=false), shift([1, 2], [1, 2]))
        @test length(shift([1, 2, 3], [3, 1, 2], checksorted=false)) == 3
    end

    # tshift passes its options on
    @test_throws r"time vector not sorted" tshift([1, 2], [2, 1], n=1)
    @test_throws r"time vector not sorted" tshift([1, 2], [2, 1], n=-1)
    @test length(tshift([1, 2], [2, 1], n=1, checksorted=false)) == 2
    @test_logs (:info, r"No checks on increment") tshift([1, 2], dates, n=Day(-1), verbose=true)
    @test_throws r"shift value" tshift([1, 2], [1, 2], n=0)
    result = @test_logs (:warn, r"shift not specified") tshift([1, 2], dates)
    @test isequal(result, [missing, 1])
end


@testset "Time Shift - edge cases" begin
    # unsigned and small integers do not wrap around
    @test isequal(tlag([1, 2, 3, 4], UInt8[0, 1, 2, 3]), [missing, 1, 2, 3])
    @test isequal(tlag([1, 2, 3, 4], UInt[1, 2, 3, 4], n=UInt(2)), [missing, missing, 1, 2])
    @test isequal(tlag([10, 20, 30], UInt8[0, 1, 255]), [missing, 10, missing])
    @test isequal(tlead([10, 20], UInt8[1, 2], n=UInt8(255)), [missing, missing])
    @test isequal(tlead([10, 20, 30], Int8[-128, 126, 127]), [missing, 30, missing])
    @test isequal(tlag([10, 20, 30], Int8[-128, -127, 127]), [missing, 10, missing])

    # a Date column that allows missing takes any period
    t = Union{Missing, Date}[Date(2020, 1, 1), Date(2020, 2, 1)]
    @test isequal(tlag([1, 2], t, n=Month(1)), [missing, 1])
    @test isequal(tlead([1, 2], t, n=Month(1)), [2, missing])

    # empty input, with and without `n`
    @test isempty(@test_logs (:warn, r"shift not specified") tshift(Int[], Int[]))
    @test isempty(tshift(Int[], Int[], n=1))
    @test eltype(tlag(Int[], Int[])) == Union{Missing, Int}
    # lengths are compared first
    for f in (tlag, tlead)
        @test_throws r"different lengths" f([1], Int[])
        @test_throws r"different lengths" f(Int[], [1])
    end

    # t - 1 == t in floating point: no value is its own lag or lead
    @test isequal(tlag([10, 20], [1e20, 2e20]), [missing, missing])
    @test isequal(tlead([10, 20], [1e20, 2e20]), [missing, missing])
    @test isequal(tlag([1, 2], [2.0^53, 2.0^53 + 2]), [missing, missing])
    @test isequal(tlead([1, 2], [2.0^53, 2.0^53 + 2], n=2.0), [2, missing])
    @test isequal(tlag([1, 2], [0.25, 0.5], n=0.25), [missing, 1])
    # vectors that do not start at index 1 are refused
    @test_throws ArgumentError tlag(ZeroBased([10, 20, 30]), [1, 2, 3])
    @test_throws ArgumentError tlead([10, 20, 30], ZeroBased([1, 2, 3]))
end
