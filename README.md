<div align="center">

<h1>BazerData.jl</h1>
<h3>Stata-style tools for DataFrames in Julia: tabulate, quantile groups, winsorize, and panels with gaps</h3>

[![CI](https://github.com/LouLouLibs/BazerData.jl/actions/workflows/CI.yml/badge.svg)](https://github.com/LouLouLibs/BazerData.jl/actions/workflows/CI.yml)
[![codecov](https://codecov.io/gh/LouLouLibs/BazerData.jl/graph/badge.svg?token=AQR1GHLLHG)](https://codecov.io/gh/LouLouLibs/BazerData.jl)
[![Docs](https://img.shields.io/badge/docs-stable-blue.svg)](https://louloulibs.github.io/BazerData.jl/stable/)
[![Julia 1.10+](https://img.shields.io/badge/Julia-1.10+-9558B2?logo=julia&logoColor=white)](https://julialang.org)
[![Lifecycle: Experimental](https://img.shields.io/badge/Lifecycle-Experimental-339999)](https://github.com/LouLouLibs/BazerData.jl)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

<img src="docs/images/tabulate.svg" alt="tabulate(df, [:island, :species]) prints counts, percentages and a histogram for the Palmer penguins" width="85%" />

</div>

***

[**tabulate**](#tabulate) · [**xtile**](#xtile) · [**winsorize**](#winsorize) · [**panel_fill**](#panel_fill) · [**tlag / tlead**](#tlag-and-tlead) · [**Install**](#installation) · [**Docs**](https://louloulibs.github.io/BazerData.jl/stable/)

***

| Function | What it does | In Stata |
|---|---|---|
| [`tabulate`](#tabulate) | Frequency tables, one-way or more | `tabulate` |
| [`xtile`](#xtile) | Quantile groups, with optional weights | `xtile` |
| [`winsorize`](#winsorize) | Clip or drop extreme values | `winsor2` |
| [`panel_fill`](#panel_fill) | Add the missing periods of a panel and fill them | `tsfill`, `ipolate` |
| [`tlag`, `tlead`, `tshift`](#tlag-and-tlead) | Lags and leads that follow time, not rows | `L.`, `F.` |

## Installation

`BazerData.jl` is in Julia's General registry:

```julia
using Pkg
Pkg.add("BazerData")

# or the development version
Pkg.add(url="https://github.com/LouLouLibs/BazerData.jl", rev="main")
```

## Usage

The examples use the [Palmer penguins](test/data/README.md), which come with the package, and need three other packages: `Pkg.add(["CSV", "DataFrames", "StatsBase"])`.

```julia
using BazerData, DataFrames, Dates, CSV

df = CSV.read(joinpath(pkgdir(BazerData), "test", "data", "penguins.csv"), DataFrame)
```

### tabulate

```julia
tabulate(df, :species)
#  species   │ Freq.  Percent  Cum           Hist.
# ───────────┼───────────────────────────────────────────────
#  Adelie    │  152    44.2    44   ███████████████████████▉
#  Chinstrap │  68     19.8    64   ██████████▋
#  Gentoo    │  124    36.0    100  ███████████████████▌

tabulate(df, [:island, :species], format_tbl=:wide)
#  -                │ Adelie  Gentoo   Chinstrap │ Total by island
# ──────────────────┼────────────────────────────┼─────────────────
#  Biscoe           │   44      124     missing  │ 168
#  Dream            │   56    missing     68     │ 124
#  Torgersen        │   52    missing   missing  │ 52
# ──────────────────┼────────────────────────────┼─────────────────
#  Total by species │  152      124       68     │ 344
```

Use `out=:df` or `out=:string` to get the table back, and `group_type=:type` to count types instead of values, which helps to find stray strings or missings in a column.

### xtile

Groups go from 1 to `n`, as in Stata. Missing values stay missing, and strings are ranked alphabetically.

```julia
xtile([3, 1, 4, 1, 5, 9, 2, 6], 4)
# [2, 1, 3, 1, 3, 4, 2, 4]

using StatsBase: Weights
xtile(df.body_mass_g, 10, weights=Weights(rand(nrow(df))))
```

More in the [xtile guide](https://louloulibs.github.io/BazerData.jl/stable/man/xtile_guide).

### winsorize

Set the bounds with probabilities, cutpoints, or a multiple of the interquartile range (the default). Values outside are replaced by the bounds, `missing`, or values you choose.

```julia
winsorize([1, 2, 3, 4, 100], cutpoints=(0, 10))
# [1, 2, 3, 4, 10]

winsorize([1, 2, 3, 4, 100], probs=(0, 0.75), replace_value=missing)
# [1, 2, 3, 4, missing]
```

More in the [winsorize guide](https://louloulibs.github.io/BazerData.jl/stable/man/winsorize_guide).

### panel_fill

Add the periods that are missing within each id, and fill them with the previous value (`:backwards`), the next one (`:forwards`), the closest one (`:nearest`) or a linear interpolation (`:linear`).

```julia
panel = DataFrame(firm  = ["A", "A", "B", "B"],
                  month = Date.(2024, [1, 4, 1, 2]),
                  price = [10.0, 16.0, 5.0, 6.0])

panel_fill(panel, :firm, :month, :price, gap=Month(1), method=:linear, flag=true)
# 6×4 DataFrame
#  Row │ firm    month       price    flag
#      │ String  Date        Float64  Symbol
# ─────┼───────────────────────────────────────
#    1 │ A       2024-01-01     10.0  original
#    2 │ A       2024-02-01     12.0  linear
#    3 │ A       2024-03-01     14.0  linear
#    4 │ A       2024-04-01     16.0  original
#    5 │ B       2024-01-01      5.0  original
#    6 │ B       2024-02-01      6.0  original
```

### tlag and tlead

The lag is the value one period earlier, or `missing` if that period is not in the data. In a panel, group by id first:

```julia
transform(groupby(panel, :firm),
    [:price, :month] => ((x, t) -> tlag(x, t, n=Month(1))) => :lag_price)
# 4×4 DataFrame
#  Row │ firm    month       price    lag_price
#      │ String  Date        Float64  Float64?
# ─────┼────────────────────────────────────────
#    1 │ A       2024-01-01     10.0  missing
#    2 │ A       2024-04-01     16.0  missing
#    3 │ B       2024-01-01      5.0  missing
#    4 │ B       2024-02-01      6.0        5.0
```

`tshift` does both: positive `n` lags, negative `n` leads.

## Coding agents

[`skills/bazerdata`](skills/bazerdata/SKILL.md) is an [Agent Skill](https://agentskills.io) for this package. Copy that folder to where your agent looks for skills, for example `~/.claude/skills/`.

## Credits

`tabulate` is forked from [TexTables.jl](https://github.com/jacobadenbaum/TexTables.jl) and inspired by [statar](https://github.com/matthieugomez/statar), as is `winsorize`. The time shifts are largely copied from [PanelShift.jl](https://github.com/FuZhiyu/PanelShift.jl) by @FuZhiyu.

Missing a feature? [Suggestions](https://github.com/LouLouLibs/BazerData.jl/issues) are welcome.

## Other packages

- [BazerUtils.jl](https://github.com/LouLouLibs/BazerUtils.jl): logging and other utilities
- [FinanceRoutines.jl](https://github.com/LouLouLibs/FinanceRoutines.jl): download and process academic financial data
- [TigerFetch.jl](https://github.com/LouLouLibs/TigerFetch.jl): download shapefiles from the US Census

## License

[MIT](LICENSE)
