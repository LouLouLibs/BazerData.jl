# Figures for the documentation, in a light and a dark version (Plots, GR backend).
#
# A page's hidden setup block includes this file; `figure` saves both versions next to the page
# and returns the markup that shows the one matching the reader's theme (CSS in
# docs/src/.vitepress/theme/style.css).
#
# Colors: the categorical palette of the FinanceRoutines.jl docs, checked for color-vision
# deficiency and stepped separately for the light (#ffffff) and dark (#1b1b1f) VitePress surfaces.

using Plots

gr()

const FIG_SERIES = (
    light = ["#205fa7", "#b44414", "#007559", "#906000", "#ab3973", "#514b98"],
    dark  = ["#338ced", "#e76624", "#00a888", "#d28e05", "#e24d8b", "#0aac23"],
)
const FIG_INK = (
    light = (text = "#3c3c43", muted = "#67676c", grid = "#e8e8ea"),
    dark  = (text = "#dfdfd6", muted = "#98989f", grid = "#2c2c30"),
)

"Plot attributes for one theme: transparent background, muted axes, light grid."
function fig_attributes(mode::Symbol)
    ink = FIG_INK[mode]
    return (
        background_color = :transparent,
        background_color_inside = :transparent,
        background_color_legend = :transparent,
        foreground_color_legend = nothing,
        foreground_color_axis = ink.muted,
        foreground_color_border = ink.muted,
        foreground_color_text = ink.muted,
        foreground_color_guide = ink.text,
        legend_font_color = ink.text,
        gridcolor = ink.grid,
        gridalpha = 1,
        framestyle = :axes,
        fontfamily = "sans-serif",
    )
end

"""
    figure(build, name; alt, size = (760, 380))

Call `build(mode, colors, ink)` for both themes; it returns a plot. Save `name_light.svg` and
`name_dark.svg` next to the page, and return the Markdown that shows the one matching the
reader's theme.
"""
function figure(build, name; alt, size = (760, 380))
    for mode in (:light, :dark)
        p = build(mode, FIG_SERIES[mode], FIG_INK[mode])
        plot!(p; size = size, fig_attributes(mode)...)
        savefig(p, "$(name)_$(mode).svg")
    end
    return DocFigure("""
        <figure class="bd-figure">
          <img class="bd-light" src="./$(name)_light.svg" alt="$(alt)">
          <img class="bd-dark" src="./$(name)_dark.svg" alt="$(alt)">
        </figure>
        """)
end

# Shown only as Markdown: DocumenterVitepress writes it into the page as is, so VitePress bundles
# the two SVGs and rewrites their paths for the site's base. (HTML output would be injected at run
# time, and the images would not be part of the site.)
struct DocFigure
    markdown::String
end
Base.show(io::IO, ::MIME"text/markdown", f::DocFigure) = print(io, f.markdown)
Base.show(io::IO, f::DocFigure) = print(io, "DocFigure")
