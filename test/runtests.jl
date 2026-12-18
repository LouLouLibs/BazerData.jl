# --------------------------------------------------------------------------------------------------
using BazerData
using Test

using CSV
using DataFrames
using Dates
using Random
import StatsBase: quantile, Weights, sample
using StreamToString

const testsuite = [
    "tabulate", 
    "xtile", "winsorize", 
    "panel_fill", "timeshift"
]

include("helpers.jl")
# --------------------------------------------------------------------------------------------------


# --------------------------------------------------------------------------------------------------
printstyled("Running tests:\n", color=:blue, bold=true)

@testset verbose=true "BazerData.jl" begin
    for test in testsuite
        println("\033[1m\033[32m  → RUNNING\033[0m: $(test)")
        include("UnitTests/$test.jl")
    end
end
# --------------------------------------------------------------------------------------------------

