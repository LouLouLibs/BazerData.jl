# ------------------------------------------------------------------------------------------
"""
    winsorize(x::AbstractVector;
        probs=nothing, cutpoints=nothing, replace_value=nothing,
        IQR=3, verbose=false)

Winsorize (clip extreme values) in a vector.
Based on Matthieu Gomez's winsorize function in the `statar` R package.

# Arguments
- `x::AbstractVector`: a vector of values

# Keywords
- `probs::Union{Tuple{Real, Real}, Nothing}`: Probability bounds for cutpoints (e.g., `(0.05, 0.95)`)
- `cutpoints::Union{Tuple{Real, Real}, Nothing}`: Explicit cutpoints for outlier thresholds.
    Default is `(median - IQR*(q75-q25), median + IQR*(q75-q25))`. Bounds can be in either order
- `replace_value`: Values to replace outliers with. Default: cutpoint values.
    Can be a tuple `(lo, hi)`, where either can be `missing`, or `missing` for both
- `IQR::Real=3`: Multiplier from the median for the interquartile range when inferring cutpoints
- `verbose::Bool=false`: Print informational messages

# Returns
- `AbstractVector`: A vector the size of x with substituted values

# Examples
```jldoctest
julia> winsorize([1, 2, 3, 4, 100], cutpoints=(0, 10)) |> print
[1, 2, 3, 4, 10]

julia> winsorize([1, 2, 3, 4, 100], probs=(0, 0.75),
           replace_value=missing) |> print
Union{Missing, Int64}[1, 2, 3, 4, missing]
```
"""
function winsorize(x::AbstractVector{T}; 
    probs::Union{Tuple{Real, Real}, Nothing} = nothing,
    cutpoints::Union{Tuple{Union{T, Real}, Union{T, Real}}, Nothing} = nothing,
    replace_value::Union{Tuple{Union{T, Real, Missing}, Union{T, Real, Missing}}, Nothing, Missing} = nothing,
    IQR::Real=3,
    verbose::Bool=false
    ) where T

    isempty(x) && error("input vector is empty")
    IQR >= 0 || error("IQR must be positive or zero, got $IQR")

    # Quantile can copy a dense numeric vector at its known length.
    # Collecting skipmissing instead grows a temporary vector incrementally.
    data = x isa Vector{<:Real} ? x : skipmissing(x)
    if !isnothing(probs)
        (minimum(probs) < 0 || maximum(probs) > 1) && error("probabilities must be in [0, 1]")
        lower_percentile = minimum(probs)
        upper_percentile = maximum(probs)
        verbose && any(ismissing, x) && (@info "Some missing data skipped in winsorizing")
        verbose && !isnothing(cutpoints) && (@info "input cutpoints ignored ... using probabilities")

        cut_lo = (lower_percentile==0) ? minimum(skipmissing(x)) : quantile(data, lower_percentile)
        cut_hi = (upper_percentile==1) ? maximum(skipmissing(x)) : quantile(data, upper_percentile)
        cutpoints = (cut_lo, cut_hi)
        
    elseif isnothing(cutpoints)
        verbose && any(ismissing, x) && (@info "Some missing data skipped in winsorizing")
        l = quantile(data, [0.25, 0.50, 0.75])
        cutpoints = (l[2] - IQR * (l[3]-l[1]), l[2] + IQR * (l[3]-l[1]) )
        verbose && @info "Inferred cutpoints are ... $cutpoints (using interquartile range x $IQR from median)"
    end

    # accept bounds in either order
    coalesce(cutpoints[1] > cutpoints[2], false) && (cutpoints = reverse(cutpoints))

    if isnothing(replace_value) # default to  cutpoints
        replace_value = (minimum(cutpoints), maximum(cutpoints))
        replace_value = convert.(Union{T, eltype(replace_value)}, replace_value)
    elseif ismissing(replace_value)
        replace_value = (missing, missing)
    end

    if any(ismissing.(replace_value))
        y = Vector{Union{T, eltype(replace_value), Missing}}(x)  # Make a copy of x that can also store missing values
    else
        y = Vector{Union{T, eltype(replace_value)}}(x)
    end
    
    if x isa Vector{<:Union{Missing,Real}}
        _replace_outliers!(y, x, cutpoints, replace_value)
    else
        y[findall(skipmissing(x .< cutpoints[1]))] .= replace_value[1]
        y[findall(skipmissing(x .> cutpoints[2]))] .= replace_value[2]
    end

    return y
end

# Preserve the order of assignments for overlapping cutpoints, and always
# compare the original values. No boolean masks or index lists are needed.
function _replace_outliers!(y, x, cuts, replacements)
    for i in eachindex(x)
        coalesce(x[i] < cuts[1], false) && (y[i] = replacements[1])
    end
    for i in eachindex(x)
        coalesce(x[i] > cuts[2], false) && (y[i] = replacements[2])
    end
end
