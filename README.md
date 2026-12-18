# Rastro.jl

Rastro plots MCMC chains from ArviZ InferenceData NetCDF files.

## Installation

Rastro requires Julia 1.12 or later. From the package prompt:

```julia
pkg> app add https://github.com/binado/Rastro.jl
```

That installs the `rastro` command. In a checkout, run it with:

```console
julia --project=. -m Rastro --help
```

## Usage

```console
julia --project=. -m Rastro corner fit.nc -o corner.png
julia --project=. -m Rastro corner control.nc treatment.nc -c plot.toml -o overlay.pdf
julia --project=. -m Rastro trace fit.nc -o trace.svg --vars mu,sigma
```

`corner` takes one or more `.nc` files and overlays them. `trace` takes one file and draws each chain beside its marginal density. `-o` chooses `.pdf`, `.png`, or `.svg`. `-c` reads a TOML or JSON config. `--help` lists the remaining options.

From Julia, call `Rastro.corner` and `Rastro.trace`. See the [documentation](https://binado.github.io/Rastro.jl/dev/) for the config fields and the public API.

## Features

- Corner plots of one posterior, or several posteriors overlaid
- Trace plots with a marginal density for each chain
- TOML and JSON configuration for labels, LaTeX, truths, parameter order, series names and colors, and figure size
- PDF, PNG, and SVG output chosen by the file extension

## Caveats

Parameters need to be real-valued and to have `chain` and `draw` dimensions. Extra dimensions become columns such as `theta[school=A]`. A single corner series uses the grayscale PairPlots style unless you set its color.

## Acknowledgements

Rastro is built with [Arguably.jl](https://github.com/binado/Arguably.jl), [StructUtils.jl](https://github.com/JuliaServices/StructUtils.jl), [InferenceObjects.jl](https://github.com/arviz-devs/InferenceObjects.jl), [PairPlots.jl](https://github.com/sefffal/PairPlots.jl), and [CairoMakie](https://docs.makie.org/).

## References

- [ArviZ InferenceData schema](https://python.arviz.org/en/stable/schema/schema.html)
- [PairPlots.jl documentation](https://sefffal.github.io/PairPlots.jl/dev/)

## License

MIT. See [LICENSE](LICENSE).
