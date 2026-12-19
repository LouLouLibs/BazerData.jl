# ------------------------------------------------------------------------------------------
"""
    panel_fill!(
        df::DataFrame,
        id_var::Symbol,
        time_var::Symbol,
        value_var::Union{Symbol, Vector{Symbol}};
        gap::Union{Int, DatePeriod} = 1,
        method::Symbol = :backwards,
        uniquecheck::Bool = true,
        flag::Bool = false
    )

Add the rows that are missing between the first and last observation of each `id_var`, and fill
`value_var` in the new rows. New rows are placed every `gap` after the previous observation.
The result is sorted by `id_var` and `time_var`.

# Arguments
- `df`: a panel dataset
- `id_var::Symbol`: the individual index dimension of the panel
- `time_var::Symbol`: the time index dimension of the panel (a number or a date)
- `value_var::Union{Symbol, Vector{Symbol}}`: the set of columns we would like to fill.
    Other columns are `missing` in the new rows

# Keywords
- `gap::Union{Int, DatePeriod} = 1` : the interval size for which we want to fill data.
    Dates need a period such as `Month(1)`; they are rounded down to it before looking for gaps
- `method::Symbol = :backwards`: how to fill the new rows
    - `:backwards` (default): the previous observation
    - `:forwards`: the next observation
    - `:nearest`: the closest observation in time (the next one if they are equally close)
    - `:linear`: linear interpolation in time, for numeric columns (integers become `Float64`)
- `uniquecheck::Bool = true`: warn if an id has several observations for the same period;
    nothing is filled between them
- `flag::Bool = false`: add a column `flag`, equal to `method` in new rows and `:original` in others

# Returns
- `DataFrame`: the input DataFrame with the new rows. If dates had to be rounded, the rounded
    dates are in an additional column named after `time_var`, e.g. `date_rounded`

# Examples
```jldoctest
julia> using DataFrames

julia> df = DataFrame(id = ["a", "a", "b"], t = [1, 4, 2], v = [10, 40, 5]);

julia> panel_fill(df, :id, :t, :v, method=:linear, flag=true)
5×4 DataFrame
 Row │ id      t      v        flag
     │ String  Int64  Float64  Symbol
─────┼──────────────────────────────────
   1 │ a           1     10.0  original
   2 │ a           2     20.0  linear
   3 │ a           3     30.0  linear
   4 │ a           4     40.0  original
   5 │ b           2      5.0  original
```
"""
function panel_fill!(
    df::DataFrame,
    id_var::Symbol, time_var::Symbol, value_var::Union{Symbol, Vector{Symbol}};
    gap::Union{Int, DatePeriod} = 1,
    method::Symbol = :backwards,
    uniquecheck::Bool = true,
    flag::Bool = false,
    )

    value_vars = value_var isa Symbol ? [value_var] : value_var
    _check_fill_args(df, id_var, time_var, value_vars, gap, method, flag)

    order = issorted(df, [id_var, time_var]) ? nothing : sortperm(df, [id_var, time_var])
    sorted(v) = isnothing(order) ? df[!, v] : df[order, v]
    ids = sorted(id_var)
    times = sorted(time_var)
    any(ismissing, times) || (times = disallowmissing(times))

    periods = gap isa DatePeriod ? _floor_dates(times, gap) : times
    is_rounded = !isequal(periods, times)
    rounded_var = Symbol(time_var, "_rounded")
    if is_rounded
        hasproperty(df, rounded_var) &&
            error("Dates need rounding to $gap but column $rounded_var already exists; please rename it")
        @warn "Using rounded time variables for consistency with gap: $gap"
    end
    if uniquecheck && _has_duplicate(ids, periods)
        @warn "Some non unique observations in dataset"
    end

    fill_rows, fill_times, gaps = _fill_grid(ids, periods, gap)

    # nothing to sort, add or convert
    if isnothing(order) && isempty(fill_rows) && method != :linear
        is_rounded && (df[!, rounded_var] = periods)
        flag && (df[!, :flag] .= :original)
        return df
    end

    df_fill = DataFrame(id_var => ids[fill_rows], time_var => fill_times)
    for v in value_vars
        df_fill[!, v] = _fill_values(sorted(v), gaps, fill_rows, method)
    end

    # Work on a copy: an error leaves df as it was, and so do other tables that share its columns
    result = isnothing(order) ? copy(df) : df[order, :]
    if is_rounded
        result[!, rounded_var] = periods
        df_fill[!, rounded_var] = fill_times
    end
    if flag
        result[!, :flag] .= :original
        df_fill[!, :flag] .= method
    end
    if !isempty(df_fill) || method == :linear
        append!(result, df_fill, cols=:union)
        sort!(result, [id_var, time_var])
    end

    return _replace_columns!(df, result)

end

# Give df the columns and metadata of `result`, without writing to its current columns
function _replace_columns!(df, result)
    select!(df, Symbol[])
    for v in propertynames(result)
        df[!, v] = result[!, v]
        for key in colmetadatakeys(result, v)
            value, style = colmetadata(result, v, key, style=true)
            colmetadata!(df, v, key, value, style=style)
        end
    end
    for key in metadatakeys(result)
        value, style = metadata(result, key, style=true)
        metadata!(df, key, value, style=style)
    end
    return df
end


"""
    panel_fill(df::AbstractDataFrame, id_var, time_var, value_var; kwargs...)

Same as [`panel_fill!`](@ref), but returns a new DataFrame and leaves `df` unchanged.
"""
function panel_fill(
    df::AbstractDataFrame,
    id_var::Symbol, time_var::Symbol, value_var::Union{Symbol, Vector{Symbol}};
    gap::Union{Int, DatePeriod} = 1,
    method::Symbol = :backwards,
    uniquecheck::Bool = true,
    flag::Bool = false
    )

    df_res = df isa DataFrame ? deepcopy(df) : deepcopy(DataFrame(df))
    return panel_fill!(df_res, id_var, time_var, value_var,
        gap = gap, method = method, uniquecheck = uniquecheck, flag = flag)

end


# ----- Input checks
function _check_fill_args(df, id_var, time_var, value_vars, gap, method, flag)
    method in (:backwards, :forwards, :nearest, :linear) || error(
        """
        Method $method not available.
        Please choose from :backwards (default), :forwards, :nearest, :linear
        """)
    gap > zero(gap) || error("gap must be positive, got $gap")

    is_date = nonmissingtype(eltype(df[!, time_var])) <: Dates.TimeType
    if is_date != (gap isa DatePeriod) && nrow(df) > 0
        error("""
            Type of gap $(typeof(gap)) and type of time variable $(eltype(df[!, time_var])) do not match;
            dates need a period such as Month(1), other time variables an integer
            """)
    end

    allunique([id_var; time_var; value_vars]) ||
        error("id_var, time_var and value_var must be different columns")
    for v in value_vars
        x = df[!, v]
        method == :linear && !(eltype(x) <: Union{Missing, Number} || all(_is_number, x)) &&
            error("Method :linear needs numbers, but column $v has type $(eltype(x))")
    end
    flag && hasproperty(df, :flag) &&
        error("flag=true adds a column named flag, which already exists; please rename it")
    return nothing
end

_is_number(x) = ismissing(x) || x isa Number

_floor_dates(times, gap) = map(t -> ismissing(t) ? missing : floor(t, gap), times)

# Rows are sorted, so duplicates are next to each other
_has_duplicate(ids, times) =
    any(i -> isequal(times[i-1], times[i]) && isequal(ids[i-1], ids[i]), 2:length(ids))


# ----- Rows to add
# One entry in `gaps` for each pair of observations with rows to add in between: the row of the
# second observation, the number of new rows, and `step`, `span` such that the j-th new row is
# a share `j * step / span` of the way. All value columns share the same grid.
function _fill_grid(ids, times, gap)
    fill_rows = Int[]
    fill_times = Vector{nonmissingtype(eltype(times))}()
    gaps = @NamedTuple{row::Int, n::Int, step::Float64, span::Float64}[]

    for i in 2:length(times)
        isequal(ids[i-1], ids[i]) || continue
        a, b = times[i-1], times[i]
        (ismissing(a) || ismissing(b)) && error("time variable is missing for id $(ids[i])")
        a == b && continue
        # Counting a calendar range is costly even for consecutive dates.
        gap isa DatePeriod && a + gap == b && continue

        grid = a:gap:b
        n = Int(length(grid)) - 1 - (last(grid) == b)   # leave out both observations
        n > 0 || continue

        # dates are rounded to the gap, so periods have equal weight whatever their length
        step, span = gap isa DatePeriod ? (1, n + 1) : (gap, _elapsed(a, b))
        push!(gaps, (; row = i, n, step, span))
        for j in 2:n+1
            push!(fill_rows, i)
            push!(fill_times, grid[j])
        end
    end

    return fill_rows, fill_times, gaps
end

# subtract integers exactly: they can be too large for Float64, or overflow
_elapsed(a, b) = Float64(b - a)
_elapsed(a::Integer, b::Integer) = Float64(widen(b) - widen(a))


# ----- Values in the new rows
function _fill_values(x, gaps, fill_rows, method)
    method == :linear && return _fill_linear(x, gaps, length(fill_rows))

    # the other methods copy an observation, so they work for any type of column
    source = copy(fill_rows)
    pos = 0
    for (row, n, step, span) in gaps, j in 1:n
        pos += 1
        is_previous = method == :backwards || (method == :nearest && 2 * j * step < span)
        source[pos] = row - is_previous
    end
    return x[source]
end

function _fill_linear(x, gaps, n_fill)
    out = Vector{promote_type(eltype(x), Float64)}(undef, n_fill)
    pos = 0
    for (row, n, step, span) in gaps
        a, b = x[row-1], x[row]
        for j in 1:n
            w = j * step / span
            out[pos += 1] = (1 - w) * a + w * b
        end
    end
    return out
end
# ------------------------------------------------------------------------------------------
