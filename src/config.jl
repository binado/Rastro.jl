"""
    SeriesConfig(; name="", color="")

Name and color for one input file, in the order the files are given.

`name` replaces the filename stem in legends. `color` is a Colors.jl name or hex
string such as `"#1f77b4"`. Leave either field empty to keep its default.
"""
@kwarg struct SeriesConfig
    name::String = ""
    color::String = ""
end

"""
    StyleConfig(; width=800, height=800, px_per_unit=1, fontsize=12, background="white", linewidth=1.25)

Size and styling for a saved figure.

`width` and `height` are the figure size in pixels. `px_per_unit` is the PNG
scale passed to CairoMakie. `linewidth` is the trace and density line width.
`background` is a Colors.jl color string.
"""
@kwarg struct StyleConfig
    width::Int = 800
    height::Int = 800
    px_per_unit::Float64 = 1.0
    fontsize::Float64 = 12.0
    background::String = "white"
    linewidth::Float64 = 1.25
end

"""
    PlotConfig(; labels=Dict(), truths=Dict(), vars=String[], series=SeriesConfig[], style=StyleConfig())

Plot settings loaded from TOML or JSON with [`load_config`](@ref).

`labels` maps a parameter or column name to the text drawn on the axes. A value
that contains `\\` or is wrapped in `\$...\$` is drawn as LaTeX.
`truths` maps those same names to reference values.
`vars` is the parameter order used when the command line does not pass `--vars`.
`series` aligns with input files, and `style` controls the figure.
"""
@kwarg struct PlotConfig
    labels::Dict{String, String} = Dict{String, String}()
    truths::Dict{String, Float64} = Dict{String, Float64}()
    vars::Vector{String} = String[]
    series::Vector{SeriesConfig} = SeriesConfig[]
    style::StyleConfig = StyleConfig()
end

function Base.:(==)(a::SeriesConfig, b::SeriesConfig)
    return a.name == b.name && a.color == b.color
end
function Base.hash(config::SeriesConfig, h::UInt)
    return hash((config.name, config.color), hash(SeriesConfig, h))
end

function Base.:(==)(a::StyleConfig, b::StyleConfig)
    return a.width == b.width &&
        a.height == b.height &&
        a.px_per_unit == b.px_per_unit &&
        a.fontsize == b.fontsize &&
        a.background == b.background &&
        a.linewidth == b.linewidth
end
function Base.hash(config::StyleConfig, h::UInt)
    return hash(
        (
            config.width,
            config.height,
            config.px_per_unit,
            config.fontsize,
            config.background,
            config.linewidth,
        ),
        hash(StyleConfig, h),
    )
end

function Base.:(==)(a::PlotConfig, b::PlotConfig)
    return a.labels == b.labels &&
        a.truths == b.truths &&
        a.vars == b.vars &&
        a.series == b.series &&
        a.style == b.style
end
function Base.hash(config::PlotConfig, h::UInt)
    return hash(
        (config.labels, config.truths, config.vars, config.series, config.style),
        hash(PlotConfig, h),
    )
end

const _CONFIG_KEYS = ("labels", "truths", "vars", "series", "style")
const _STYLE_KEYS = ("width", "height", "px_per_unit", "fontsize", "background", "linewidth")
const _SERIES_KEYS = ("name", "color")

"""
    load_config(path) -> PlotConfig

Read a `.toml` or `.json` file and build a [`PlotConfig`](@ref) with
`StructUtils.make`. Unknown fields and invalid values raise [`RastroError`](@ref).
"""
function load_config(path::AbstractString)::PlotConfig
    isfile(path) || throw(RastroError("config file not found: $path"))
    ext = lowercase(splitext(path)[2])
    data = try
        if ext == ".toml"
            TOML.parsefile(path)
        elseif ext == ".json"
            JSON.parsefile(path)
        else
            throw(RastroError("config file must end in .toml or .json, got $(repr(ext))"))
        end
    catch err
        err isa RastroError && rethrow()
        throw(RastroError("could not parse config $(repr(path)): $(sprint(showerror, err))"))
    end
    return config_from_data(data)
end

function config_from_data(data::AbstractDict)::PlotConfig
    data isa AbstractDict || throw(RastroError("config root must be a table"))
    _check_keys(data, _CONFIG_KEYS, "config field")
    haskey(data, "labels") && _check_string_map(data["labels"], "labels")
    haskey(data, "truths") && _check_number_map(data["truths"], "truths")
    haskey(data, "vars") && _check_string_vector(data["vars"], "vars")
    if haskey(data, "series")
        data["series"] isa AbstractVector || throw(RastroError("series must be a list"))
        for (index, entry) in enumerate(data["series"])
            _check_keys(entry, _SERIES_KEYS, "series[$index] field")
        end
    end
    haskey(data, "style") && _check_keys(data["style"], _STYLE_KEYS, "style field")
    config = try
        StructUtils.make(PlotConfig, data)
    catch err
        throw(RastroError("invalid config: $(sprint(showerror, err))"))
    end
    return validate_config!(config)
end

function validate_config!(config::PlotConfig)
    style = config.style
    style.width > 0 || throw(RastroError("style.width must be positive"))
    style.height > 0 || throw(RastroError("style.height must be positive"))
    style.px_per_unit > 0 || throw(RastroError("style.px_per_unit must be positive"))
    style.fontsize > 0 || throw(RastroError("style.fontsize must be positive"))
    style.linewidth > 0 || throw(RastroError("style.linewidth must be positive"))
    parse_color(style.background)
    names = normalize_names(config.vars)
    allunique(names) || throw(RastroError("vars contains duplicate parameters"))
    for (key, value) in config.labels
        isempty(strip(key)) && throw(RastroError("a label name is empty"))
        isempty(strip(value)) && throw(RastroError("label for $(repr(key)) is empty"))
    end
    for key in keys(config.truths)
        isempty(strip(key)) && throw(RastroError("a truth name is empty"))
    end
    seen = Set{String}()
    for entry in config.series
        isempty(strip(entry.color)) || parse_color(entry.color)
        name = strip(entry.name)
        isempty(name) && continue
        name in seen && throw(RastroError("duplicate series name $(repr(name))"))
        push!(seen, name)
    end
    return config
end

function load_optional_config(path::Union{Nothing, AbstractString})
    path === nothing && return PlotConfig()
    stripped = strip(path)
    isempty(stripped) && throw(RastroError("config path is empty"))
    return load_config(stripped)
end

function split_parameters(text::AbstractString)
    parts = String[]
    buffer = Char[]
    depth = 0
    for char in text
        if char == '['
            depth += 1
            push!(buffer, char)
        elseif char == ']'
            depth > 0 && (depth -= 1)
            push!(buffer, char)
        elseif char == ',' && depth == 0
            push!(parts, String(buffer))
            empty!(buffer)
        else
            push!(buffer, char)
        end
    end
    push!(parts, String(buffer))
    return parts
end

function normalize_names(vars::AbstractVector)::Vector{String}
    names = String[]
    for var in vars
        for piece in split_parameters(String(var))
            name = strip(piece)
            isempty(name) && throw(RastroError("parameter name is empty"))
            push!(names, name)
        end
    end
    return names
end

function requested_variables(cli_vars, config::PlotConfig)
    names = normalize_names(cli_vars)
    return isempty(names) ? normalize_names(config.vars) : names
end

function _check_keys(data, allowed, what::AbstractString)
    data isa AbstractDict || throw(RastroError("$what must be a table"))
    unknown = String[]
    for key in keys(data)
        name = String(key)
        name in allowed || push!(unknown, name)
    end
    isempty(unknown) || throw(RastroError("unknown $what: $(join(sort!(unknown), ", "))"))
    return nothing
end

function _check_string_map(data, what::AbstractString)
    data isa AbstractDict || throw(RastroError("$what must be a table of strings"))
    for (key, value) in data
        key isa AbstractString || throw(RastroError("$what keys must be strings"))
        value isa AbstractString ||
            throw(RastroError("$what value for $(repr(String(key))) must be a string"))
    end
    return nothing
end

function _check_number_map(data, what::AbstractString)
    data isa AbstractDict || throw(RastroError("$what must be a table of numbers"))
    for (key, value) in data
        key isa AbstractString || throw(RastroError("$what keys must be strings"))
        value isa Real || throw(RastroError("$what value for $(repr(String(key))) must be a number"))
    end
    return nothing
end

function _check_string_vector(data, what::AbstractString)
    data isa AbstractVector || throw(RastroError("$what must be a list of strings"))
    for value in data
        value isa AbstractString || throw(RastroError("$what must contain only strings"))
    end
    return nothing
end
