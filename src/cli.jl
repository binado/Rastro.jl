"""
Plot overlaid posterior corner plots from InferenceData files.
"""
@command struct Corner
    "InferenceData NetCDF files (`.nc`). Pass more than one to overlay them."
    @positional files::Vector{String} required hint = :file value_name = "FILE"
    "Output path. The extension selects `.pdf`, `.png`, or `.svg`."
    @option output::String = "corner.png" short = 'o' hint = :file value_name = "PATH"
    "TOML or JSON file of labels, truths, variables, series, and style."
    @option config::Union{Nothing, String} = nothing short = 'c' hint = :file value_name = "FILE"
    "InferenceData group to read."
    @option group::String = "posterior" value_name = "GROUP"
    "Parameters to plot, in order. Repeat the option or separate names with commas. Commas inside brackets are kept."
    @option vars::Vector{String} = String[] value_name = "NAME"
end

"""
Plot chain traces and marginal densities from an InferenceData file.
"""
@command struct Trace
    "InferenceData NetCDF file (`.nc`)."
    @positional file::String hint = :file value_name = "FILE"
    "Output path. The extension selects `.pdf`, `.png`, or `.svg`."
    @option output::String = "trace.png" short = 'o' hint = :file value_name = "PATH"
    "TOML or JSON file of labels, truths, variables, series, and style."
    @option config::Union{Nothing, String} = nothing short = 'c' hint = :file value_name = "FILE"
    "InferenceData group to read."
    @option group::String = "posterior" value_name = "GROUP"
    "Parameters to plot, in order. Repeat the option or separate names with commas. Commas inside brackets are kept."
    @option vars::Vector{String} = String[] value_name = "NAME"
end

"""
Plot MCMC chains from ArviZ InferenceData files.
"""
@subcommands RastroCLI Corner Trace

function handle(cmd::Corner)
    corner(
        cmd.files,
        cmd.output;
        config = load_optional_config(cmd.config),
        group = cmd.group,
        vars = cmd.vars,
    )
    return nothing
end

function handle(cmd::Trace)
    trace(
        cmd.file,
        cmd.output;
        config = load_optional_config(cmd.config),
        group = cmd.group,
        vars = cmd.vars,
    )
    return nothing
end

"""
    julia_main(args::Vector{String}) -> Int

Run the `rastro` command and return its exit status. Parsing errors return `2`.
[`RastroError`](@ref) returns `1`. This is the function behind `@main`.
"""
function julia_main(args::Vector{String})::Int
    try
        return Arguably.main(handle, RastroCLI, args; program = "rastro")
    catch err
        if err isa RastroError
            println(stderr, "rastro: ", err.message)
            return 1
        end
        rethrow()
    end
end

function @main(args::Vector{String})
    return julia_main(args)
end
