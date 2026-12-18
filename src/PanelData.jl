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

# Arguments
- `df::AbstractDataFrame`: a panel dataset
- `id_var::Symbol`: the individual index dimension of the panel
- `time_var::Symbol`: the time index dimension of the panel (must be integer or a date)
- `value_var::Union{Symbol, Vector{Symbol}}`: the set of columns we would like to fill

# Keywords
- `gap::Union{Int, DatePeriod} = 1` : the interval size for which we want to fill data
- `method::Symbol = :backwards`: the interpolation method to fill the data
    options are: `:backwards` (default), `:forwards`, `:linear`, `:nearest`
- `uniquecheck::Bool = true`: check if panel is clean
- `flag::Bool = false`: flag the interpolated values

# Returns
- `DataFrame`: the input DataFrame with interpolated rows appended

# Examples
- See tests
"""
function panel_fill!(
    df::DataFrame,
    id_var::Symbol, time_var::Symbol, value_var::Union{Symbol, Vector{Symbol}};
    gap::Union{Int, DatePeriod} = 1, 
    method::Symbol = :backwards, 
    uniquecheck::Bool = true,
    flag::Bool = false,
    )
 
    # prepare the data
    sort!(df, [id_var, time_var])
    if value_var isa Symbol
        value_var = [value_var]
    end
    if uniquecheck
        _has_duplicate(df, id_var, time_var) &&
            (@warn "Some non unique observations in dataset")
    end

    time_var_r = join([string(time_var), "rounded"], "_") # clean up if dates
    if gap isa DatePeriod
        if !(eltype(df[!, time_var]) <: Dates.AbstractTime)
            error(
                """
                Type of gap $(typeof(gap)) and type of time variable $(eltype(df[!, time_var])) do not match
                """
            )
        else
            df[!, time_var_r] .= floor.(df[!, time_var], gap)
            if !isequal(df[!, time_var_r], df[!, time_var])
                @warn "Using rounded time variables for consistency with gap: $gap"
            end
        end
    else
        df[!, time_var_r] .= df[!, time_var]
    end

    if method == :backwards
        interpolate_method = BSpline(Constant(Previous))
    elseif method == :forwards
        interpolate_method = BSpline(Constant(Next))
    elseif method == :nearest
        interpolate_method = BSpline(Constant())
    elseif method == :linear
        interpolate_method = BSpline(Linear())
    else
        error(
            """
            Method $method not available.
            Please choose from :backwards (default), :forwards, :nearest, :linear
            """
            )
    end

    rounded = Symbol(time_var_r)
    if _can_fill_columns(df, id_var, time_var, rounded, value_var, gap)
        df_fill = _fill_columns(df, id_var, rounded, value_var, gap, method)
    else
        df_fill = _fill_chunks(df, id_var, time_var_r, value_var, gap, interpolate_method)
    end

    # clean up the output
    if flag 
        df_fill[!, :flag] .= method
    end
    if isequal(df[!, time_var_r], df[!, time_var])
        rename!(df_fill, time_var_r => time_var)
        select!(df, Not(time_var_r))
    else # if they are not all the same we are going to fill
        transform!(df_fill, time_var_r => time_var)
    end

    if flag
        df[!, :flag] .= :original
    end

    append!(df, df_fill, cols=:union)
    sort!(df, [id_var, time_var])

    return df

end


""" 
    panel_fill(...)

    Same as `panel_fill!`, but returns a new DataFrame and leaves `df` unchanged
"""    
function panel_fill(
    df::DataFrame,
    id_var::Symbol, time_var::Symbol, value_var::Union{Symbol, Vector{Symbol}};
    gap::Union{Int, DatePeriod} = 1, 
    method::Symbol = :backwards, 
    uniquecheck::Bool = true,
    flag::Bool = false
    )

    df_res = deepcopy(df)

    panel_fill!(df_res, id_var, time_var, value_var,
        gap = gap, method = method, uniquecheck = uniquecheck, flag = flag)
    
    return df_res

end

# The keys have already been sorted. Avoid hashing every row for common
# key types whose ordering is consistent with isequal.
function _has_duplicate(df, id, time)
    ids, times = df[!, id], df[!, time]
    if eltype(ids) in (Int, String) && eltype(times) in (Int, Date, Dates.DateTime)
        return _adjacent_duplicate(ids, times)
    end
    return any(nonunique(df, [id, time]))
end

function _adjacent_duplicate(ids, times)
    for i in 2:length(ids)
        if isequal(ids[i-1], ids[i]) && isequal(times[i-1], times[i])
            return true
        end
    end
    return false
end

# Fast path for ordinary sorted panels. Keep per-pair construction for
# overlapping names, nonstandard keys and value types whose interpolation
# can fail or change element type depending on the endpoints.
function _can_fill_columns(df, id, time, rounded, vars, gap)
    id in (time, rounded) && return false
    isempty(vars) && return false
    T = eltype(df[!, time])
    if gap isa Int
        T === Int || return false
    else
        T in (Date, Dates.DateTime) || return false
    end
    K = Base.nonmissingtype(eltype(df[!, id]))
    isconcretetype(K) && K <: Union{Integer, AbstractFloat, String, Symbol, Date} || return false
    for v in vars
        (v in (id, time, rounded) || !hasproperty(df, v)) && return false
        eltype(df[!, v]) in (Int, Float64, Float32, Union{Missing,Float64}) || return false
    end
    return true
end

# The initial sort already orders each id by time, and flooring preserves
# that order. Record only gaps, so all value columns can share the same grid.
function _fill_grid(ids, times, gap)
    fill_ids = Vector{eltype(ids)}()
    fill_times = Vector{eltype(times)}()
    gaps = Tuple{Int,Int}[]
    has_pair = false
    for i in 2:length(times)
        isequal(ids[i-1], ids[i]) || continue
        has_pair = true
        a, b = times[i-1], times[i]
        # Counting a calendar range is costly even for consecutive dates.
        gap isa DatePeriod && a < b && a + gap == b && continue
        grid = range(a, b; step=sign(b-a) * gap)
        # Exclude both ends of the range even if its last point is short of b.
        count = length(grid) - 2
        count > 0 || continue
        push!(gaps, (i, count))
        for j in 2:count+1
            push!(fill_ids, ids[i])
            push!(fill_times, grid[j])
        end
    end
    return has_pair, fill_ids, fill_times, gaps
end

function _fill_columns(df, id, rounded, vars, gap, method)
    has_pair, ids, times, gaps = _fill_grid(df[!, id], df[!, rounded], gap)
    has_pair || return DataFrame() # preserve the existing empty/singleton error
    result = DataFrame()
    result[!, id] = ids
    result[!, rounded] = times
    for v in vars
        result[!, v] = _fill_values(df[!, v], gaps, length(times), method)
    end
    return result
end

function _fill_values(x, gaps, n, method)
    # Even an empty interpolation promotes integers on append. Use the
    # original scale and order of operations for bitwise agreement.
    T = eltype(x)
    linear = method === :linear
    S = T === Int || (T === Float32 && linear) ? Float64 : T
    out = Vector{S}(undef, n)
    pos = 1
    for (i, count) in gaps
        a, b = x[i-1], x[i]
        if linear
            scale = range(1, 2, count+2)[2:end-1]
            for u in scale
                w = u - 1
                out[pos] = w*b + (1-w)*a
                pos += 1
            end
        else
            # Nearest chooses the right endpoint on an exact tie.
            left = method === :backwards ? count :
                   method === :forwards ? 0 : count ÷ 2
            for j in 1:count
                out[pos] = j <= left ? a : b
                pos += 1
            end
        end
    end
    return out
end

function _fill_chunks(df, id_var, time_var_r, value_var, gap, interpolate_method)
    gdf = groupby(df, [id_var])
    fill_chunks = DataFrame[]

    for id_gdf in eachindex(gdf)
        subdf = gdf[id_gdf]

        if nrow(subdf) > 1
            sort!(subdf, time_var_r)
            rowdf_init = subdf[1, :]
            for rowdf in eachrow(subdf)[2:end]

                old_t = rowdf_init[time_var_r]
                enum_t = rowdf[time_var_r]

                t_fill = collect(range(old_t, enum_t, step=sign(enum_t-old_t) * gap))[2:end-1]
                group_fill = DataFrame(
                    Dict(Symbol(time_var_r) => t_fill, id_var => id_gdf[1]))
                N_fill = nrow(group_fill)
                scale_xs = range(1, 2, N_fill+2)[2:end-1]

                interp_dict = Dict(
                    v => interpolate([rowdf_init[v], rowdf[v]], interpolate_method)
                    for v in value_var)
                var_fill = DataFrame(
                    Dict(v => interp_dict[v].(scale_xs) for v in value_var))

                push!(fill_chunks, hcat(group_fill, var_fill))
                rowdf_init = rowdf
            end
        end
    end

    return isempty(fill_chunks) ? DataFrame() : vcat(fill_chunks...)
end
