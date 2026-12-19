# ------------------------------------------------------------------------------------------

# StataUtils.jl

# Collection of functions that replicate some stata utilities
# ------------------------------------------------------------------------------------------



# ------------------------------------------------------------------------------------------
# List of exported functions
# tabulate
# xtile
# ------------------------------------------------------------------------------------------


# ------------------------------------------------------------------------------------------
"""
    tabulate(df::AbstractDataFrame, cols::Union{Symbol, Vector{Symbol}};
        group_type=:value, reorder_cols=true, format_tbl=:long, format_stat=:freq,
        skip_stat=nothing, out=:stdout)

Frequency tabulation inspired by Stata's `tabulate` command.
Forked from TexTables.jl and inspired by https://github.com/matthieugomez/statar

# Arguments
- `df::AbstractDataFrame`: Input DataFrame to analyze
- `cols::Union{Symbol, Vector{Symbol}}`: Single column name or vector of column names to tabulate
- `group_type::Union{Symbol, Vector{Symbol}}=:value`: Specifies how to group each column:
    - `:value`: Group by the actual values in the column
    - `:type`: Group by the type of values in the column
    - `Vector{Symbol}`: Vector combining `:value` and `:type` for different columns
- `reorder_cols::Bool=true`  Whether to sort the output by sortable columns
- `format_tbl::Symbol=:long` `:long` for one row per combination, `:wide` to spread the last column (Stata's two-way table)
- `format_stat::Symbol=:freq`  Statistic in a wide table, `:freq` or `:pct`
- `skip_stat::Union{Nothing, Symbol, Vector{Symbol}}=nothing`  Statistics to leave out, among `:freq`, `:pct`, `:cum` and `:freq_hist`; only for long tables with `out=:string`
- `out::Symbol=:stdout`  Output format:
    - `:stdout`  Print formatted table to standard output (returns nothing)
    - `:df`  Print the table and return the result as a DataFrame
    - `:string` Return the formatted table as a string

# Returns
- `Nothing` if `out=:stdout`
- `DataFrame` if `out=:df`
- `String` if `out=:string`

# Output Format
The resulting table contains the following columns:
- Specified grouping columns (from `cols`)
- `freq`: Frequency count; missing values are counted like any other value
- `pct`: Percentage of total
- `cum`: Cumulative percentage
- `freq_hist`: Histogram of the frequencies

If a grouping column already has one of these names, the statistic is called `freq_1`, etc.

# Examples
```jldoctest
julia> using DataFrames

julia> df = DataFrame(x = ["b", "a", "b", "b"], y = [1, 1, 1, missing]);

julia> tabulate(df, :x)
 x │ Freq.  Percent  Cum           Hist.
───┼───────────────────────────────────────────────
 a │   1     25.0    25   ████████
 b │   3     75.0    100  ███████████████████████▉

julia> tabulate(df, [:x, :y], out=:df).freq == [1, 2, 1]
 x  y       │ Freq.  Percent  Cum           Hist.
────────────┼───────────────────────────────────────────────
 a  1       │   1     25.0    25   ████████████
 b  1       │   2     50.0    75   ███████████████████████▉
 b  missing │   1     25.0    100  ████████████
true
```

See also the [guide](@ref Tabulate).
"""
function tabulate(
    df::AbstractDataFrame, cols::Union{Symbol, Vector{Symbol}};
    group_type::Union{Symbol, Vector{Symbol}}=:value,
    reorder_cols::Bool=true,
    format_tbl::Symbol=:long,
    format_stat::Symbol=:freq,
    skip_stat::Union{Nothing, Symbol, Vector{Symbol}}=nothing,
    out::Symbol=:stdout)

    cols isa Symbol && (cols = [cols])
    N_COLS = length(cols)

    out ∈ (:stdout, :df, :string) || error("out must be :stdout, :df or :string, got :$out")
    if N_COLS == 1 && format_tbl != :long
        @warn "Converting format_tbl to :long"
        format_tbl = :long
    end
    format_tbl ∈ (:long, :wide) || error("Table format_tbl must be :long or :wide")

    if isempty(df)
        @warn "Input Dataframe is empty ..."
        return nothing
    end

    df_out, new_cols, stats = _tabulate_compute(df, cols, group_type, reorder_cols)

    if format_tbl == :long
        return _tabulate_render_long(df_out, new_cols, stats, N_COLS, out, skip_stat)
    else  # :wide
        return _tabulate_render_wide(df_out, new_cols, stats, N_COLS, format_stat, out)
    end
end


# ----- Computation: groupby, combine, sort, pct/cum transforms
# Returns the table, the names of its grouping columns, and the names of its statistics
function _tabulate_compute(df, cols, group_type, reorder_cols)
    group_types = group_type isa Symbol ? fill(group_type, length(cols)) : group_type
    all(in((:value, :type)), group_types) || error("""
        \ngroup_type input must specify either ':value' or ':type' for columns;
        options are :value, :type, or a vector combining the two;
        see help for more information
        """)
    length(group_types) == length(cols) ||
        error("group_type and cols must be the same size; see help for more information")

    # grouping columns, in the order of `cols`
    new_cols = [g == :type ? Symbol(c, "_typeof") : c for (c, g) in zip(cols, group_types)]
    df_groups = all(==(:value), group_types) ? df :
        select(df, [g == :type ? (c => ByRow(typeof) => n) : (c => n)
                    for (c, g, n) in zip(cols, group_types, new_cols)], copycols=false)

    # a statistic gets a suffix if a grouping column already has its name
    stats = map((freq=:freq, pct=:pct, cum=:cum, freq_hist=:freq_hist)) do name
        while name in new_cols
            name = Symbol(name, "_1")
        end
        name
    end
    df_out = combine(groupby(df_groups, new_cols), nrow => stats.freq, proprow => stats.pct)

    if reorder_cols
        cols_sortable = filter(c -> _is_sortable(df_out[!, c]), new_cols)
        if !isempty(cols_sortable)
            sort!(df_out, cols_sortable)  # order before we build cumulative
        end
    end
    df_out[!, stats.cum] = Int.(round.(cumsum(df_out[!, stats.pct]) .* 100, digits=0))
    df_out[!, stats.pct] = df_out[!, stats.pct] .* 100

    return df_out, new_cols, stats
end

# Missing values sort last, so only the type of the other values matters
function _is_sortable(x)
    K = nonmissingtype(eltype(x))
    K === Union{} && return true
    hasmethod(isless, Tuple{K, K}) || return false
    try
        sort(x)     # values inside a container, e.g. a tuple, may still not compare
        return true
    catch e
        e isa MethodError || rethrow()
        return false
    end
end


# ----- Long format rendering
function _tabulate_render_long(df_out, new_cols, stats, N_COLS, out, skip_stat)
    max_freq = maximum(df_out[!, stats.freq])
    max_pct = ceil(Int, maximum(df_out[!, stats.pct]))
    df_out[!, stats.freq_hist] = text_histogram(df_out[!, stats.freq], width=24)

    # highlighter with gradient for the freq/pct/cum columns (rest is cyan)
    col_highlighters = vcat(
        map(i -> TextHighlighter((data, row, col) -> col == i, crayon"cyan bold"), 1:N_COLS),
        hl_custom_gradient(cols=(N_COLS+1), colorscheme=:Oranges_9, scale=max_freq),
        hl_custom_gradient(cols=(N_COLS+2), colorscheme=:Greens_9,  scale=max_pct),
        hl_custom_gradient(cols=(N_COLS+3), colorscheme=:Greens_9, scale=100),
    )

    # when skip_stat is provided and output is string, filter columns
    if out == :string && !isnothing(skip_stat)
        all_stats = [:freq, :pct, :cum, :freq_hist]
        skip_list = skip_stat isa Vector ? skip_stat : [skip_stat]
        col_stat = setdiff(all_stats, skip_list)
        N_COL_STAT = length(col_stat)

        stat_headers = Dict(:freq=>"Freq.", :pct=>"Percent", :cum=>"Cum", :freq_hist=>"Hist.")
        stat_formats = Dict(:freq=>"%d", :pct=>"%.1f", :cum=>"%d", :freq_hist=>"%s")
        stat_colorschemes = Dict(
            :freq => (:Oranges_9, max_freq),
            :pct  => (:Greens_9, max_pct),
            :cum  => (:Greens_9, 100),
        )

        column_labels = vcat(string.(new_cols),
            [stat_headers[k] for k in col_stat])
        formatters = vcat(
            [fmt__printf("%s", 1:N_COLS)],
            [fmt__printf(stat_formats[k], [N_COLS + i]) for (i, k) in enumerate(col_stat)]
        )
        # rebuild highlighters for the filtered column layout
        filtered_highlighters = vcat(
            map(i -> TextHighlighter((data, row, col) -> col == i, crayon"cyan bold"), 1:N_COLS),
            [haskey(stat_colorschemes, k) ?
                hl_custom_gradient(cols=N_COLS+i, colorscheme=stat_colorschemes[k][1], scale=stat_colorschemes[k][2]) :
                TextHighlighter((data, row, col) -> col == N_COLS+i, crayon"white")
             for (i, k) in enumerate(col_stat)]
        )
        alignment = vcat(repeat([:l], N_COLS), repeat([:c], N_COL_STAT))

        df_render = select(df_out, new_cols, [stats[k] for k in col_stat])
        return _render_pretty_table(df_render, out;
            vlines=[N_COLS],
            alignment=alignment,
            column_labels=column_labels, formatters=formatters, highlighters=filtered_highlighters)
    end

    # default: all stat columns
    column_labels = [string.(new_cols); "Freq."; "Percent"; "Cum"; "Hist."]
    formatters = [
        fmt__printf("%s", 1:N_COLS),
        fmt__printf("%d", [N_COLS+1, N_COLS+3]),
        fmt__printf("%.1f", [N_COLS+2]),
    ]
    alignment = vcat(repeat([:l], N_COLS), :c, :c, :c, :c)

    return _render_pretty_table(df_out, out;
        vlines=[N_COLS],
        alignment=alignment,
        column_labels=column_labels, formatters=formatters, highlighters=col_highlighters)
end


# ----- Wide format rendering
function _tabulate_render_wide(df_out, new_cols, stats, N_COLS, format_stat, out)
    format_stat ∈ (:freq, :pct) || error("format_stat must be :freq or :pct, got :$format_stat")
    N_GROUP_COLS = N_COLS - 1

    # temporary names keep the row variables apart from columns named after values
    row_cols = string.(new_cols[1:N_GROUP_COLS])
    row_names = ["r:$i" for i in 1:N_GROUP_COLS]
    df_out = rename(select(df_out, new_cols, stats[format_stat]), [row_names; "key"; "stat"])
    df_out = unstack(df_out, row_names, "key", "stat",
        allowmissing=true, renamecols=(v -> "v:$v"))
    value_cols = chop.(names(df_out)[N_COLS:end], head=2, tail=0)
    column_labels = [row_cols; value_cols]
    N_VAR_COLS   = size(df_out, 2) - N_GROUP_COLS

    if format_stat == :freq

        # frequency: add row and column totals
        total_row_des = "Total by $(string(new_cols[N_COLS]))"
        total_col_des = join(vcat("Total by ", join(string.(new_cols[1:(N_COLS-1)]), ", ")))

        sum_cols = sum.(skipmissing.(eachcol(df_out[:, range(1+N_GROUP_COLS; length=N_VAR_COLS)])))
        row_vector = vcat([total_row_des], repeat(["-"], max(0, N_GROUP_COLS-1)), sum_cols)
        df_out = vcat(df_out,
            DataFrame(permutedims(row_vector)[:, end+1-size(df_out,2):end], names(df_out)))
        sum_rows = sum.(skipmissing.(eachrow(df_out[:, range(1+N_GROUP_COLS; length=N_VAR_COLS)])))
        col_vector = rename(DataFrame(total = sum_rows), "total" => total_col_des)
        df_out = hcat(df_out, col_vector)
        column_labels = [["-"^i for i in 1:N_GROUP_COLS]; value_cols; total_col_des]

        col_highlighters = vcat(
            map(i -> TextHighlighter((data, row, col) -> col == i, crayon"cyan bold"), 1:N_GROUP_COLS),
            [ hl_custom_gradient(cols=i, colorscheme=:Greens_9,
                    scale = ceil(Int, maximum(skipmissing(df_out[1:end-1, i]))))
              for i in  range(1+N_GROUP_COLS; length=N_VAR_COLS) ],
            TextHighlighter((data, row, col) -> col == size(df_out, 2), crayon"green")
        )

        formatters = [
            fmt__printf("%s", 1:N_GROUP_COLS),
            fmt__printf("%d", range(1+N_GROUP_COLS; length=N_VAR_COLS+1)),
        ]

        hlines = [size(df_out, 1) - 1]  # separate the totals row
        vlines = [N_GROUP_COLS, N_GROUP_COLS+N_VAR_COLS]
        alignment = vcat(repeat([:l], N_GROUP_COLS), repeat([:c], N_VAR_COLS), [:l])

    elseif format_stat == :pct

        col_highlighters = vcat(
            map(i -> TextHighlighter((data, row, col) -> col == i, crayon"cyan bold"), 1:N_GROUP_COLS),
            [ hl_custom_gradient(cols=i, colorscheme=:Greens_9,
                    scale = ceil(Int, maximum(skipmissing(df_out[:, i]))) )
              for i in  range(1+N_GROUP_COLS; length=N_VAR_COLS) ],
        )

        formatters = [
            fmt__printf("%s", 1:N_GROUP_COLS),
            fmt__printf("%.1f", range(1+N_GROUP_COLS; length=N_VAR_COLS)),
        ]

        hlines = Int[]
        vlines = [0, N_GROUP_COLS, N_GROUP_COLS+N_VAR_COLS]
        alignment = vcat(repeat([:l], N_GROUP_COLS), repeat([:c], N_VAR_COLS))

    end

    # in a DataFrame, names that appear twice get a suffix; the printed table shows them as they are
    rename!(df_out, column_labels, makeunique=true)
    return _render_pretty_table(df_out, out;
        hlines=hlines, vlines=vlines,
        alignment=alignment, column_labels=column_labels,  # names only, no eltype row
        formatters=formatters, highlighters=col_highlighters)
end


# ----- Unified pretty_table output handler (stdout / df / string)
# `hlines`: data rows followed by a horizontal line (one is always drawn under the labels)
# `vlines`: data columns followed by a vertical line (0 is the left border)
function _render_pretty_table(df, out::Symbol;
    hlines::Vector{Int}=Int[], vlines::Vector{Int}=Int[], pt_kwargs...)

    N = size(df, 2)
    common = (
        table_format = TextTableFormat(
            horizontal_line_at_beginning = false,
            horizontal_line_after_column_labels = true,
            horizontal_lines_at_data_rows = hlines,
            horizontal_line_after_data_rows = false,
            vertical_line_at_beginning = 0 in vlines,
            vertical_lines_at_data_columns = filter(j -> 0 < j < N, vlines),
            vertical_line_after_data_columns = N in vlines),
        style = TextTableStyle(
            table_border = crayon"bold yellow",
            first_line_column_label = crayon"bold light_green"),
        show_column_labels = true,
    )

    if out ∈ [:stdout, :df]
        pretty_table(df; common..., vertical_crop_mode=:middle, pt_kwargs...)
        return out == :stdout ? nothing : df
    else  # :string
        return pretty_table(String, df; common...,
            fit_table_in_display_horizontally=false, fit_table_in_display_vertically=false,
            pt_kwargs...)
    end
end
# --------------------------------------------------------------------------------------------------


# --------------------------------------------------------------------------------------------------
function hl_custom_gradient(;
    cols::Int=0,
    colorscheme::Symbol=:Oranges_9,
    scale::Int=1)

    TextHighlighter(
    (data, i, j) -> j == cols,
    (h, data, i, j) -> begin
        if ismissing(data[i, j])
            return Crayon(foreground=(128, 128, 128))  # Use a default color for missing values
        end
        color = get(colorschemes[colorscheme], data[i, j], (0, scale))
        return Crayon(foreground=(round(Int, color.r * 255),
                                  round(Int, color.g * 255),
                                  round(Int, color.b * 255)))
    end
)

end
# --------------------------------------------------------------------------------------------------


# --------------------------------------------------------------------------------------------------
# From https://github.com/mbauman/Sparklines.jl/blob/master/src/Sparklines.jl
# Unicode characters:
# █ (Full block, U+2588)
# ⣿ (Full Braille block, U+28FF)
# ▓ (Dark shade, U+2593)
# ▒ (Medium shade, U+2592)
# ░ (Light shade, U+2591)
# ◼ (Small black square, U+25FC)

function text_histogram(frequencies; width=12)
    blocks = [" ", "▏", "▎", "▍", "▌", "▋", "▊", "▉", "█"]
    max_freq = maximum(frequencies)
    max_freq == 0 && return fill(" " ^ width, length(frequencies))
    scale = (width * 8 - 1) / max_freq  # Subtract 1 to ensure we don't exceed width

    function bar(f)
        units = round(Int, f * scale)
        full_blocks = div(units, 8)
        remainder = units % 8
        rpad(repeat("█", full_blocks) * blocks[remainder + 1], width)
    end
    bar.(frequencies)
end
# --------------------------------------------------------------------------------------------------



# --------------------------------------------------------------------------------------------------

"""
    xtile(data::AbstractVector, n_quantiles::Integer;
        weights::Union{Weights{<:Real}, Nothing} = nothing)

Create quantile groups using Julia's built-in weighted quantile functionality.

Groups are numbered from 1 (lowest values) to `n_quantiles` (highest values), as in Stata.
A value equal to a cutpoint goes in the lower group, so tied values always share a group and
some groups can be empty. Strings are ranked alphabetically, and missing values stay missing.

# Arguments
- `data`: Values to group
- `n_quantiles`: Number of groups
- `weights`: Optional `StatsBase.Weights`, one per observation

# Examples
```jldoctest
julia> using StatsBase: Weights

julia> xtile([10, 40, 20, 30], 2) |> print
[1, 2, 1, 2]

julia> xtile([10, 40, 20, 30], 2, weights=Weights([1, 5, 1, 1])) |> print
[1, 2, 1, 1]
```
"""
function xtile(
    data::AbstractVector{T},
    n_quantiles::Integer;
    weights::Union{Weights{<:Real}, Nothing} = nothing
)::Vector{Int} where T <: Real

    N = length(data)
    _check_xtile_args(N, n_quantiles, weights)
    n_groups = Int(n_quantiles)
    n_groups > N && (@warn "More quantiles than data")

    probs = range(0, 1, length=n_groups + 1)[2:end]
    if weights === nothing
        weights = UnitWeights{T}(N)
    end

    # Cutpoints are floating point numbers. Count large integers from the smallest one, so that
    # neighbouring values stay distinct, and compare them with the cutpoints as integers.
    values = collect(data)
    if T <: Integer && N > 0 && maximum(x -> abs(float(x)), values) >= maxintfloat(Float64)
        exact = T <: Base.BitInteger64 ? Int128.(values) : BigInt.(values)
        values = exact .- minimum(exact)
        cuts = quantile(Float64.(values), weights, probs)
    else
        cuts = quantile(values, weights, probs)
    end

    # the last cutpoint is the maximum; `min` guards against rounding in weighted quantiles
    return min.(searchsortedfirst.(Ref(cuts), values), n_groups)
end

# String version: use lexicographic rank, then delegate to numeric xtile
function xtile(
    data::AbstractVector{T},
    n_quantiles::Integer;
    weights::Union{Weights{<:Real}, Nothing} = nothing
)::Vector{Int} where T <: AbstractString

    sorted_cats = sort(unique(data))
    rank_map = Dict(cat => i for (i, cat) in enumerate(sorted_cats))
    ranks = [rank_map[d] for d in data]

    return xtile(ranks, n_quantiles; weights=weights)
end

function _check_xtile_args(N, n_quantiles, weights)
    n_quantiles < 1 && error("n_quantiles must be >= 1")
    weights !== nothing && length(weights) != N &&
        throw(ArgumentError("weights and data must have the same length, got $(length(weights)) and $N"))
    return nothing
end

# Dealing with missing and Numbers
function xtile(
    data::AbstractVector{T},
    n_quantiles::Integer;
    weights::Union{Weights{<:Real}, Nothing} = nothing
)::Vector{Union{Int, Missing}} where {T <: Union{Missing, AbstractString, Number}}

    _check_xtile_args(length(data), n_quantiles, weights)

    # Identify valid (non-missing) data
    data_notmissing_idx = findall(!ismissing, data)

    if isempty(data_notmissing_idx)  # If all values are missing, return all missing
        return fill(missing, length(data))
    end

    # columns such as Vector{Number} are fine if the values are numbers, or strings
    valid_type = Base.nonmissingtype(T)
    if !(valid_type <: Real || valid_type <: AbstractString)
        index = findfirst(K -> all(i -> data[i] isa K, data_notmissing_idx), (Real, AbstractString))
        isnothing(index) && error("xtile needs real numbers or strings, got values of type $valid_type")
        valid_type = (Real, AbstractString)[index]
    end
    valid_data = convert(Vector{valid_type}, @view data[data_notmissing_idx])
    valid_weights = weights === nothing ? nothing : Weights(@view weights[data_notmissing_idx])

    # Compute quantile groups on valid data
    valid_result = xtile(valid_data, n_quantiles; weights=valid_weights)

    # Allocate result array with correct type
    result = Vector{Union{Int, Missing}}(missing, length(data))
    result[data_notmissing_idx] .= valid_result  # Assign computed quantile groups

    return result
end
# --------------------------------------------------------------------------------------------------

