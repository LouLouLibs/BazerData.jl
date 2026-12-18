# Test data

## penguins.csv

Palmer penguins, simplified version: 344 rows, 7 columns, missing values are empty fields, so a plain
`CSV.read(path, DataFrame)` gives the right types.

- **Source**: `inst/extdata/penguins.csv` from
  [allisonhorst/palmerpenguins](https://github.com/allisonhorst/palmerpenguins) at commit
  `433439c8b013eff3d36c847bb7a27fa0d7e353d8`, the file read by `PalmerPenguins.load()` in
  PalmerPenguins.jl 0.1.4. The only change is `NA` replaced by an empty field.
- **Licence**: [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) (`LICENSE.md` and
  `DESCRIPTION` in the source repository).
- **Citation**: Gorman KB, Williams TD, Fraser WR (2014) Ecological Sexual Dimorphism and
  Environmental Variability within a Community of Antarctic Penguins (Genus *Pygoscelis*).
  PLoS ONE 9(3): e90081. https://doi.org/10.1371/journal.pone.0090081
