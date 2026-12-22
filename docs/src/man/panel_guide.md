# Panel data

Panels often have gaps: a firm is missing for a quarter, or a fund stops reporting for a year. [`tlag`](@ref) and [`tlead`](@ref) use the time variable rather than the previous row, so a gap gives `missing` instead of a wrong lag. [`panel_fill`](@ref) adds the missing periods.

## Lags and leads

```@example panel
using BazerData, DataFrames, Dates

df = DataFrame(firm = ["A", "A", "A", "B", "B"],
               year = [2001, 2002, 2004, 2001, 2002],
               x    = [1, 2, 4, 10, 20])

transform!(groupby(df, :firm),
    [:x, :year] => tlag => :lag_x,
    [:x, :year] => tlead => :lead_x)
```

Firm A has no observation in 2003, so there is no lag in 2004 and no lead in 2002.

!!! warning "Always group by id"
    `tlag(df.x, df.year)` on the whole table does not know about firms. It stops with an error when years repeat or go back, but if they happen to be increasing it would mix firms.

Within each group, times must be increasing with no duplicates; sort first with `sort!(df, [:firm, :year])`.

For another number of periods use `n`. [`tshift`](@ref) takes both signs: positive for lags, negative for leads.

```@example panel
transform(groupby(df, :firm),
    [:x, :year] => ((x, t) -> tlag(x, t, n=2)) => :lag2_x)
```

### Dates

With dates, the default is one day. Give the period you want:

```@example panel
t = [Date(2024, 1, 1), Date(2024, 2, 1), Date(2024, 4, 1)]
tlag([1, 2, 4], t, n=Month(1))
```

The match is exact, which matters for end-of-month dates. One month before April 30 is March 30, not March 31:

```@example panel
t = [Date(2024, 3, 31), Date(2024, 4, 30)]
tlag([3, 4], t, n=Month(1))
```

Use the first day of the month instead:

```@example panel
tlag([3, 4], firstdayofmonth.(t), n=Month(1))
```

For `DateTime`, the period must be in milliseconds, for example `n=Millisecond(Hour(1))`.

## Fill the gaps

`panel_fill` adds a row for each missing period between two observations of the same id. It does not add periods before the first observation or after the last one.

```@example panel
prices = DataFrame(firm  = ["A", "A", "B", "B"],
                   month = Date.(2024, [1, 4, 1, 2]),
                   price = [10.0, 16.0, 5.0, 6.0],
                   note  = ["a1", "a4", "b1", "b2"])

panel_fill(prices, :firm, :month, :price, gap=Month(1), flag=true)
```

Only the columns you name are filled; here `note` is `missing` in the new rows. `flag=true` marks them.

### Methods

`method` sets the value in the new rows. Between a price of 10 in January and 16 in April:

```@example panel
A = prices[1:2, [:firm, :month, :price]]
result = DataFrame(month = Date.(2024, 1:4))
for method in [:backwards, :forwards, :nearest, :linear]
    A_filled = panel_fill(A, :firm, :month, :price, gap=Month(1), method=method)
    result[!, method] = A_filled.price
end
result
```

- `:backwards` (the default) looks back: it carries the previous value forward.
- `:forwards` takes the next value.
- `:nearest` takes the closest one in time, and the next one if they are equally close.
- `:linear` interpolates. It needs numbers, and integer columns become `Float64`.

The first three copy values, so they work with any type of column.

### Dates that are not aligned

Dates are rounded down to `gap` before looking for gaps. If that changes any of them, there is a warning, and the result has an extra column with the rounded dates:

```@example panel
ends = DataFrame(firm = "A",
                 date = [Date(2024, 1, 31), Date(2024, 4, 30)],
                 x    = [1.0, 4.0])
panel_fill(ends, :firm, :date, :x, gap=Month(1))
```

Observed rows keep their own date, while new rows get the first day of the period. To take lags afterwards, use the rounded column.

### Integer times

`gap` is a number of units, 1 by default. New rows start from the previous observation, so if `gap` does not divide the distance the last step is shorter:

```@example panel
df_int = DataFrame(id = 1, t = [1, 6], x = [0.0, 5.0])
panel_fill(df_int, :id, :t, :x, gap=2, method=:linear)
```

### Duplicates and missing values

- Several observations of an id in the same period give a warning. They are all kept, and nothing is filled between them.
- A missing value is treated like any other: it is carried into the new rows, and interpolating from it gives `missing`. Drop those rows first if you want to fill over them.
- A missing time is an error if the id has other rows.

`panel_fill!` does the same and changes the table in place.
