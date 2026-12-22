# Quantile groups

[`xtile`](@ref) splits values into groups of about the same size, like Stata's [xtile](https://www.stata.com/manuals/dpctile.pdf). Groups are numbered from 1, for the lowest values, to `n`.

```@setup xtile
using BazerData, Random
include(pkgdir(BazerData, "docs", "figtheme.jl"))
```

```@example xtile
using BazerData
xtile([3, 1, 4, 1, 5, 9, 2, 6], 4)
```

Quintiles of a normal distribution:

```@example xtile
Random.seed!(3) # hide
x = randn(10_000)
q = xtile(x, 5)
figure("xtile_quintiles"; alt="Histogram of x, coloured by quintile") do mode, colors, ink # hide
    p = histogram(; xlabel="x", legend=:topright) # hide
    for i in 1:5 # hide
        histogram!(p, x[q .== i], bins=-4:0.1:4, linewidth=0, # hide
            color=colors[i], label="group $i") # hide
    end # hide
    p # hide
end # hide
```

## Ties and missing values

Equal values are always in the same group, so groups can have different sizes, and some can be empty. A value equal to a cutpoint goes in the lower group.

```@example xtile
xtile([1, 2, 2, 2, 2, 3], 3)
```

Missing values stay missing and do not count:

```@example xtile
xtile([1, missing, 2, 3, 4], 2)
```

## Weights

With [weights](https://juliastats.org/StatsBase.jl/stable/weights/) from StatsBase, groups have about the same total weight instead of the same number of observations. Here the largest value weighs as much as the three others:

```@example xtile
using StatsBase: Weights
xtile([1, 2, 3, 4], 2, weights=Weights([1, 1, 1, 3]))
```

## Within groups

```@example xtile
using CSV, DataFrames
file = joinpath(pkgdir(BazerData), "test", "data", "penguins.csv")
df = CSV.read(file, DataFrame)
transform!(groupby(df, :species),
    :body_mass_g => (x -> xtile(x, 4)) => :quartile)
tabulate(df, [:species, :quartile], format_tbl=:wide)
```

## Text

Strings are ranked alphabetically:

```@example xtile
xtile(["delta", "alpha", "charlie", "bravo"], 2)
```

See [Coming from Stata](stata.md) for how the cutpoints differ from Stata's.
