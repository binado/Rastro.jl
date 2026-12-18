"""
    Rastro

Plot MCMC chains from ArviZ InferenceData NetCDF files.

The `rastro` app is installed with `pkg> app add`. [`julia_main`](@ref) is the
testable entry point behind `@main`. `corner` overlays posterior samples and
`trace` draws chain traces beside marginal densities.
"""
module Rastro

using Arguably: Arguably, @command, @option, @positional, @subcommands
using CairoMakie: CairoMakie, Makie
using Colors: Colorant
using DimensionalData: DimensionalData
using InferenceObjects: from_netcdf
using JSON: JSON
using NCDatasets: NCDatasets
using PairPlots: PairPlots
using StructUtils: StructUtils, @kwarg
using TOML: TOML

include("error.jl")
include("config.jl")
include("style.jl")
include("samples.jl")
include("corner.jl")
include("trace.jl")
include("cli.jl")

export julia_main, load_config, load_samples, corner, trace
export PlotConfig, SeriesConfig, StyleConfig, SampleTable, RastroError
export Corner, Trace, RastroCLI

end
