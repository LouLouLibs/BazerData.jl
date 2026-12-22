# Tabulate

[`tabulate`](@ref) prints how often each value, or combination of values, appears.

```@example tab
using BazerData, CSV, DataFrames

file = joinpath(pkgdir(BazerData), "test", "data", "penguins.csv")
df = CSV.read(file, DataFrame)
tabulate(df, :species)
```

`Cum` is the cumulative percentage. Missing values have their own row, at the end:

```@example tab
tabulate(df, :sex)
```

## Several columns

With several columns, each combination in the data is a row:

```@example tab
tabulate(df, [:island, :species])
```

`format_tbl=:wide` spreads the last column, like a two-way table in Stata. Combinations that are not in the data show as `missing`:

```@example tab
tabulate(df, [:island, :species], format_tbl=:wide)
```

For percentages of the whole table instead of counts:

```@example tab
tabulate(df, [:island, :species], format_tbl=:wide, format_stat=:pct)
```

## Find values of the wrong type

`group_type=:type` counts types instead of values. It shows, for instance, text in a column of numbers:

```@example tab
messy = DataFrame(x = [1, 2, 2, "NA", missing], y = ["c", "c", "b", "z", "d"])
tabulate(messy, :x, group_type=:type)
```

With several columns, choose for each one:

```@example tab
tabulate(messy, [:x, :y], group_type=[:type, :value])
```

## Use the result

By default the table is printed and nothing is returned. `out=:df` also prints it, and returns a `DataFrame`:

```@example tab
counts = tabulate(df, :species, out=:df)
counts.freq
```

`out=:string` returns the text without printing, for a log file say. It is the only output where `skip_stat` drops some of the statistics:

```@example tab
print(tabulate(df, :species, out=:string, skip_stat=[:cum, :freq_hist]))
```

## Order of the rows

Rows are sorted by the columns you ask for, in that order. `reorder_cols=false` leaves them as `groupby` returns them. Columns whose values cannot be compared, such as a mix of text and numbers, are not sorted.
