# Coming from Stata

The closest equivalents, with `df` a `DataFrame`. The differences are listed below the table.

| Stata | BazerData |
|:---|:---|
| `tabulate x, missing` | `tabulate(df, :x)` |
| `tabulate x y, missing` | `tabulate(df, [:x, :y], format_tbl=:wide)` |
| `xtile q = x, nq(10)` | `df.q = xtile(df.x, 10)` |
| `xtile q = x [aw=w], nq(10)` | `df.q = xtile(df.x, 10, weights=Weights(df.w))` |
| `winsor2 x, cuts(1 99)` | `df.x_w = winsorize(df.x, probs=(0.01, 0.99))` |
| `winsor2 x, cuts(1 99) trim` | `df.x_tr = winsorize(df.x, probs=(0.01, 0.99), replace_value=missing)` |
| `xtset id t` then `gen lx = L.x` | `transform!(groupby(df, :id), [:x, :t] => tlag => :lx)` |
| `gen fx = F.x` | `transform!(groupby(df, :id), [:x, :t] => tlead => :fx)` |
| `tsfill`, then carry `x` forward | `panel_fill(df, :id, :t, :x)` |
| `tsfill`, then `ipolate x t, by(id)` | `panel_fill(df, :id, :t, :x, method=:linear)` |

`Weights` comes from [StatsBase](https://juliastats.org/StatsBase.jl/stable/weights/).

## What is different

**There is no `xtset`.** Functions on vectors know nothing about ids, so lags, quantile groups and winsorizing within a group go through `groupby`:

```julia
transform!(groupby(df, :industry),
    :x => (x -> winsorize(x, probs=(0.01, 0.99))) => :x_w)
```

Lags also need each group to be sorted by time; `sort!(df, [:id, :t])` does it, and `tlag` stops with an error otherwise.

**Missing values are counted by `tabulate`.** Stata leaves them out unless you add `missing`. For the same here, use `tabulate(dropmissing(df, :x), :x)`.

**Quantile groups can differ at the margin.** Both number groups from 1 and put a value equal to a cutpoint in the lower group, but the cutpoints are not the same. Julia interpolates between observations, while Stata takes an observation or the midpoint of two. With few observations this moves some values:

```@example stata
using BazerData # hide
xtile(1:6, 4)       # Stata's formula gives 1, 1, 2, 3, 3, 4
```

**`missing` is not larger than every number.** In Stata `x > 100` is true when `x` is missing. In Julia it is `missing`, and the functions here skip missing values.

**Daily dates and monthly lags.** Stata counts in the unit of the time variable (`%td`, `%tm`). Here the time variable is usually a `Date`, and the unit is given by `n` or `gap`, as in `n=Month(1)`. See [Panel data](panel_guide.md).

## Related packages

- [statar](https://github.com/matthieugomez/statar): Stata-like functions in R, which inspired several functions here
- [Binscatters.jl](https://github.com/matthieugomez/Binscatters.jl): binned scatter plots
- [Douglass.jl](https://github.com/jmboehm/Douglass.jl): Stata-like syntax for DataFrames
