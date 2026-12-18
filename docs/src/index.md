# Rastro.jl

Rastro plots MCMC chains from [ArviZ](https://python.arviz.org/en/stable/schema/schema.html)
InferenceData NetCDF files. `corner` draws a pair plot, including overlays of
several files. `trace` draws each chain beside its marginal density.

```@contents
Pages = ["index.md"]
Depth = 2
```

## Install

Rastro requires Julia 1.12 or later.

```julia
import Pkg
Pkg.Apps.add(url="https://github.com/binado/Rastro.jl")
```

Run a checkout without installing the app:

```console
julia --project=. -m Rastro --help
```

## Corner plots

```console
julia --project=. -m Rastro corner fit.nc -o corner.png
julia --project=. -m Rastro corner control.nc treatment.nc -c plot.toml -o overlay.pdf
```

Each positional argument is an InferenceData `.nc` file. More than one file
overlays the posteriors. `-o` / `--output` selects the file, and the extension
selects PDF, PNG, or SVG. `--group` chooses the InferenceData group and
defaults to `posterior`. `--vars` chooses parameters, in order. Repeat it or
separate names with commas. A comma inside brackets stays in the name, so
`--vars 'matrix[feature=x, class=A]'` selects that column.

## Trace plots

```console
julia --project=. -m Rastro trace fit.nc -o trace.svg --vars mu,sigma
```

`trace` takes one `.nc` file. Each selected parameter is a row: chain traces on
the left and a marginal density for each chain on the right. A configured truth
is a dashed horizontal line.

## Configuration

`-c` / `--config` reads a `.toml` or `.json` file into [`PlotConfig`](@ref)
with `StructUtils.make`. `--vars` replaces `vars` from the file when you pass
it. `--group` is command-line only.

```toml
vars = ["mu", "sigma", "theta[school=A]"]

[labels]
mu = "$\\mu$"
sigma = "scale"
"theta[school=A]" = "school A"

[truths]
mu = 0.0
sigma = 1.0

[[series]]
name = "control"
color = "#1f77b4"

[[series]]
name = "treatment"
color = "#ff7f0e"

[style]
width = 900
height = 900
px_per_unit = 2
fontsize = 14
background = "white"
linewidth = 1.25
```

`labels` accepts plain text or LaTeX. A value wrapped in `$...$`, or one that
contains a backslash, is drawn as math. `truths` are reference values for the
selected parameters. Labels and truths for parameters that this command does
not plot are ignored. Unknown names are errors. `series` follows the input files in order: `name` is the
legend entry and `color` is a Colors.jl name or hex string. Extra series
entries are an error. Files without an entry use the filename stem and the
default color cycle.

`width` and `height` are the figure size in pixels. `px_per_unit` is the PNG
scale. `linewidth` is used for trace and density lines. A single corner series
uses PairPlots' grayscale style; a color on that series, or more than one file,
uses the overlay style.

Unknown fields, unknown parameters, invalid colors, and parameters that are not
real-valued or have no `chain` and `draw` dimensions are errors.

## Columns

Scalar parameters keep their names. Other dimensions are expanded in dimension
order, with the last dimension changing fastest:

```text
theta[school=A]
matrix[feature=x, class=A]
```

`--vars theta` selects every `theta` column. `--vars theta[school=A]` selects
one column. The same names are used in `labels` and `truths`. A vector
parameter needs a column name there, because one reference value cannot label
every component.

Samples that are missing or non-finite are omitted. Chain and draw coordinates
must be integers. Both the Julia `(draw, chain)` dimension order and the Python
ArviZ `(chain, draw)` order are read by dimension name.

## Library

The same operations are available from Julia. [`julia_main`](@ref) returns the
process exit status without exiting.

```julia
using Rastro

Rastro.corner(["fit.nc"], "corner.pdf"; vars=["mu", "sigma"])
Rastro.trace("fit.nc", "trace.png"; group="prior")
Rastro.load_samples("fit.nc"; vars=["mu"])
```

See the [API reference](api/reference.md) for the public types and functions.
