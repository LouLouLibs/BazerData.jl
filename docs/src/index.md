# BazerData.jl

Stata-style tools for [DataFrames](https://dataframes.juliadata.org/stable/) in Julia.

| Function | What it does | Guide |
|:---|:---|:---|
| [`tabulate`](@ref) | Frequency tables, one-way or more | [Tabulate](man/tabulate_guide.md) |
| [`xtile`](@ref) | Quantile groups, with optional weights | [Quantile groups](man/xtile_guide.md) |
| [`winsorize`](@ref) | Clip or drop extreme values | [Winsorize](man/winsorize_guide.md) |
| [`panel_fill`](@ref) | Add the missing periods of a panel and fill them | [Panel data](man/panel_guide.md) |
| [`tlag`](@ref), [`tlead`](@ref), [`tshift`](@ref) | Lags and leads that follow time, not rows | [Panel data](man/panel_guide.md) |

If you know the Stata commands, start with [Coming from Stata](man/stata.md).

## Installation

The package is in Julia's General registry and needs Julia 1.10 or later:

```julia
using Pkg
Pkg.add("BazerData")
```

## A quick tour

The guides use the [Palmer penguins](https://allisonhorst.github.io/palmerpenguins/), which come with the package. Reading them needs `CSV` and `DataFrames`.

```@example tour
using BazerData, CSV, DataFrames

file = joinpath(pkgdir(BazerData), "test", "data", "penguins.csv")
df = CSV.read(file, DataFrame)
tabulate(df, :species)
```

Put penguins in four groups by weight, and limit the influence of extreme flippers, within each species:

```@example tour
transform!(groupby(df, :species),
    :body_mass_g => (x -> xtile(x, 4)) => :weight_group,
    :flipper_length_mm => (x -> winsorize(x, probs=(0.05, 0.95))) => :flipper_w)
cols = [:species, :body_mass_g, :weight_group, :flipper_length_mm, :flipper_w]
first(df[:, cols], 5)
```

Fill the gaps of a panel, then take lags by firm:

```@example tour
using Dates

panel = DataFrame(firm  = ["A", "A", "B", "B"],
                  month = Date.(2024, [1, 4, 1, 2]),
                  price = [10.0, 16.0, 5.0, 6.0])

filled = panel_fill(panel, :firm, :month, :price,
    gap=Month(1), method=:linear, flag=true)
transform(groupby(filled, :firm),
    [:price, :month] => ((x, t) -> tlag(x, t, n=Month(1))) => :lag_price)
```

## Other packages

- [BazerUtils.jl](https://github.com/LouLouLibs/BazerUtils.jl): logging and other utilities
- [FinanceRoutines.jl](https://github.com/LouLouLibs/FinanceRoutines.jl): download and process academic financial data
- [TigerFetch.jl](https://github.com/LouLouLibs/TigerFetch.jl): download shapefiles from the US Census
