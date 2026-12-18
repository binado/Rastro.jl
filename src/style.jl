function parse_color(text::AbstractString)
    stripped = strip(text)
    isempty(stripped) && throw(RastroError("color is empty"))
    try
        return parse(Colorant, stripped)
    catch
        throw(RastroError("invalid color $(repr(text))"))
    end
end

# Dollar-wrapped strings and strings that contain a backslash are LaTeX.
function display_text(text::AbstractString)
    stripped = strip(text)
    body = strip(stripped, '$')
    latex = occursin('\\', stripped) || (body != stripped)
    return latex ? Makie.LaTeXString(body) : String(text)
end

function save_figure(path::AbstractString, figure; px_per_unit::Real)
    stripped = String(strip(path))
    isempty(stripped) && throw(RastroError("output path is empty"))
    ext = lowercase(splitext(stripped)[2])
    if ext == ".png"
        raster = true
    elseif ext == ".pdf" || ext == ".svg"
        raster = false
    else
        throw(RastroError("output must end in .pdf, .png, or .svg, got $(repr(path))"))
    end
    directory = dirname(stripped)
    isempty(directory) || mkpath(directory)
    if raster
        CairoMakie.save(stripped, figure; px_per_unit = Float64(px_per_unit))
    else
        CairoMakie.save(stripped, figure)
    end
    return stripped
end

struct SeriesSpec
    name::String
    color::Union{Nothing, Colorant}
    named::Bool
end

function series_specs(paths, config::PlotConfig)
    n_files = length(paths)
    n_series = length(config.series)
    n_series > n_files && throw(
        RastroError("config lists $n_series series for $n_files file(s)"),
    )
    multi = n_files > 1
    specs = SeriesSpec[]
    seen = Set{String}()
    for (index, path) in enumerate(paths)
        fallback = splitext(basename(path))[1]
        if index <= n_series
            entry = config.series[index]
            explicit = strip(entry.name)
            name = isempty(explicit) ? fallback : explicit
            color = isempty(strip(entry.color)) ? nothing : parse_color(entry.color)
            named = multi || !isempty(explicit)
        else
            name = fallback
            color = nothing
            named = multi
        end
        if named
            name in seen && throw(RastroError("duplicate series name $(repr(name))"))
            push!(seen, name)
        end
        push!(specs, SeriesSpec(name, color, named))
    end
    return specs
end
