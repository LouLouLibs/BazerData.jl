# Winsorize

[`winsorize`](@ref) replaces values outside of two bounds, by default with the bounds themselves. Missing values are ignored and stay missing.

```@setup wins
using BazerData, Random
include(pkgdir(BazerData, "docs", "figtheme.jl"))
function compare(x, y, name; alt)
    figure(name; alt=alt) do mode, colors, ink
        p = histogram(x, bins=-4:0.1:4, linewidth=0, color=ink.muted,
            alpha=0.35, label="original")
        histogram!(p, collect(skipmissing(y)), bins=-4:0.1:4, linewidth=0,
            color=colors[2], alpha=0.6, label="winsorized")
    end
end
```

## Choose the bounds

**Probabilities** set the bounds at quantiles of the data:

```@example wins
using BazerData
Random.seed!(3) # hide
x = randn(10_000)
x_w = winsorize(x, probs=(0.05, 0.95))
compare(x, x_w, "winsorize_probs"; # hide
    alt="The tails of the distribution are moved to the 5th and 95th percentiles") # hide
```

Use 0 or 1 to leave one side alone:

```@example wins
extrema(winsorize(x, probs=(0, 0.8))) .== extrema(x)
```

**Cutpoints** set them directly, and do not have to be symmetric:

```@example wins
winsorize([-50, 1, 2, 3, 100], cutpoints=(0, 10))
```

**With neither**, the bounds are the median plus or minus three times the interquartile range. Change the multiple with `IQR`; `verbose=true` prints the bounds.

```@example wins
winsorize([1, 2, 3, 4, 100], IQR=2)
```

## Choose the replacement

`replace_value=missing` drops the values instead of moving them, which is called trimming:

```@example wins
x_t = winsorize(x, cutpoints=(-2.575, 1.96), replace_value=missing)
compare(x, x_t, "winsorize_trim"; alt="The tails of the distribution are removed") # hide
```

A pair gives one replacement for each side, and either can be `missing`:

```@example wins
winsorize([-50, 1, 2, 3, 100], cutpoints=(0, 10), replace_value=(0, missing))
```

## In a DataFrame

```@example wins
using CSV, DataFrames
file = joinpath(pkgdir(BazerData), "test", "data", "penguins.csv")
df = CSV.read(file, DataFrame)

transform!(df,
    :body_mass_g => (x -> winsorize(x, probs=(0.1, 0.9))) => :body_mass_w)
range_of(x) = [extrema(skipmissing(x))]
combine(df, :body_mass_g => range_of => :original,
    :body_mass_w => range_of => :winsorized)
```

Several columns at once:

```@example wins
vars = ["bill_length_mm", "bill_depth_mm", "flipper_length_mm"]
transform!(df,
    vars .=> (x -> winsorize(x, probs=(0.005, 0.995))) .=> vars .* "_w")
names(df, r"_w$")
```

Within groups, with bounds for each species:

```@example wins
transform!(groupby(df, :species),
    :body_mass_g => (x -> winsorize(x, probs=(0.1, 0.9))) => :body_mass_w)
combine(groupby(df, :species), :body_mass_w => range_of => :bounds)
```

StatsBase has a similar function, [`winsor`](https://juliastats.org/StatsBase.jl/stable/robust/#StatsBase.winsor), which replaces a share or a number of observations on each side.
