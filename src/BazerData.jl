module BazerData

# --------------------------------------------------------------------------------------------------
import ColorSchemes: get, colorschemes
import Crayons: @crayon_str
import Dates: Date
import DataFrames: AbstractDataFrame, ByRow, colmetadata, colmetadata!, colmetadatakeys, DataFrame,
    disallowmissing, groupby, combine, metadata, metadata!, metadatakeys, nrow, proprow,
    rename, rename!, select, select!, transform, transform!, unstack
import Dates: format, now, DatePeriod, Dates, Dates.AbstractTime, ISODateTimeFormat
import PrettyTables: Crayon, fmt__printf, pretty_table, TextHighlighter, TextTableFormat,
    TextTableStyle
import StatsBase: quantile, UnitWeights, Weights
# --------------------------------------------------------------------------------------------------


# --------------------------------------------------------------------------------------------------
# Import functions
include("PanelData.jl")
include("TimeShift.jl")
include("StataUtils.jl")
include("Winsorize.jl")
# --------------------------------------------------------------------------------------------------


# --------------------------------------------------------------------------------------------------
# List of exported functions
export panel_fill, panel_fill!
export tlead, tlag, tshift
export tabulate 
export xtile
export winsorize
# --------------------------------------------------------------------------------------------------

end
