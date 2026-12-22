# Build the documentation locally:
#   julia --project=docs docs/make.jl
# then preview it (the site is in docs/build/1):
#   python3 -m http.server -d docs/build/1

using BazerData
using Documenter
using DocumenterVitepress

DocMeta.setdocmeta!(BazerData, :DocTestSetup, :(using BazerData);
    recursive=true)

makedocs(;
    format = MarkdownVitepress(
        repo = "github.com/LouLouLibs/BazerData.jl",
        devbranch = "main",
        devurl = "dev",
    ),
    repo = Remotes.GitHub("LouLouLibs", "BazerData.jl"),
    sitename = "BazerData.jl",
    modules = [BazerData],
    authors = "Erik Loualiche",
    # index.md is the home page, reached from the site title. Not listed here: VitePress does not
    # match its sidebar link (/index) to the page (/), so it showed "Next page: Home" on itself.
    pages = [
        "Coming from Stata" => "man/stata.md",
        "Guides" => [
            "Tabulate" => "man/tabulate_guide.md",
            "Quantile groups" => "man/xtile_guide.md",
            "Winsorize" => "man/winsorize_guide.md",
            "Panel data" => "man/panel_guide.md",
        ],
        "Library" => [
            "Reference" => "lib/public.md",
            "Internals" => "lib/internals.md",
        ],
    ],
)

# The repository must be spelled with GitHub's case (LouLouLibs): Documenter compares it with
# GITHUB_REPOSITORY and does not deploy otherwise.
DocumenterVitepress.deploydocs(;
    repo = "github.com/LouLouLibs/BazerData.jl",
    target = "build",
    branch = "gh-pages",
    devbranch = "main",
    push_preview = true,
)
