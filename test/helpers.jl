# Helpers shared by the unit tests

# Palmer penguins table; see data/README.md for source and licence
load_penguins() = CSV.read(joinpath(@__DIR__, "data", "penguins.csv"), DataFrame)

# Run `f` and return the exception it throws, or `nothing` if it succeeds
function caught(f)
    try
        f()
        return nothing
    catch e
        return e
    end
end

# An error raised on purpose, as opposed to one that leaks from an internal call
is_clear_error(e) = e isa Union{ArgumentError, DimensionMismatch, ErrorException}

# True if `f` returns `expected` or refuses the input with a clear error.
# Used for known bugs where either fix is fine but the current result is wrong.
function correct_or_rejected(f, expected)
    local result
    e = caught(() -> (result = f()))
    return isnothing(e) ? isequal(result, expected) : is_clear_error(e)
end

# `tabulate(...; out=:df)` without the table it prints
tabulate_df(args...; kwargs...) =
    redirect_stdout(() -> tabulate(args...; out=:df, kwargs...), devnull)

# Same tables, with round-off allowed in column `v` only
same_panel(a, b) = isequal(select(a, Not(:v)), select(b, Not(:v))) && a.v ≈ b.v

# Text table as a vector of rows, each row a vector of cells; rules between rows are dropped
table_cells(s) = [split(replace(l, '│' => ' ')) for l in split(chomp(s), '\n')
                  if !startswith(strip(l), r"[─├┼]")]

# Vector-like type with indices starting at 0
struct ZeroBased{T} <: AbstractVector{T}
    data::Vector{T}
end
Base.size(v::ZeroBased) = size(v.data)
Base.axes(v::ZeroBased) = (Base.IdentityUnitRange(0:length(v.data)-1),)
Base.getindex(v::ZeroBased, i::Int) = v.data[i+1]
