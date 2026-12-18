function colored_layers()
    return (
        PairPlots.Scatter(filtersigma = 2),
        PairPlots.Contour(sigmas = 2:2),
        PairPlots.Contourf(alpha = 0.6, sigmas = 1:1),
        PairPlots.MarginDensity(linewidth = 2.0f0),
    )
end

function corner_inputs(tables::Vector{SampleTable}, specs)
    inputs = Any[]
    multi = length(tables) > 1
    for (table, spec) in zip(tables, specs)
        data = columns_namedtuple(table)
        label = spec.named ? spec.name : nothing
        if multi
            color_kwargs = spec.color === nothing ? (;) :
                (; color = spec.color, strokecolor = spec.color)
            push!(inputs, PairPlots.Series(data; label, color_kwargs...))
        elseif spec.color === nothing
            push!(inputs, data)
        else
            series = PairPlots.Series(
                data;
                label,
                color = spec.color,
                strokecolor = spec.color,
            )
            push!(inputs, series => colored_layers())
        end
    end
    return inputs
end

function truth_input(truths::Dict{Symbol, Float64}, variables::AbstractVector{Symbol})
    isempty(truths) && return nothing
    pairs = Pair{Symbol, Float64}[]
    for var_name in variables
        haskey(truths, var_name) || continue
        push!(pairs, var_name => truths[var_name])
    end
    isempty(pairs) && return nothing
    values = NamedTuple{Tuple(first.(pairs))}(Tuple(last.(pairs)))
    return PairPlots.Truth(values; label = "truth", color = :black, linestyle = :dash)
end

function corner_figure(tables, specs, labels, truths, style::StyleConfig)
    inputs = corner_inputs(tables, specs)
    truth = truth_input(truths, tables[1].variables)
    truth === nothing || push!(inputs, truth)
    figure = CairoMakie.Figure(;
        size = (style.width, style.height),
        fontsize = style.fontsize,
        backgroundcolor = parse_color(style.background),
    )
    PairPlots.pairplot(figure.layout, inputs...; labels)
    return figure
end

function render_corner(
        paths::Vector{String},
        config::PlotConfig;
        group::AbstractString,
        vars::Vector{String},
    )
    isempty(paths) && throw(RastroError("corner needs at least one InferenceData file"))
    requested = requested_variables(vars, config)
    specs = series_specs(paths, config)
    tables = SampleTable[]
    expanded_ref = nothing
    for path in paths
        expanded = load_expanded(path, group)
        table = select_samples(expanded, requested)
        if expanded_ref === nothing
            expanded_ref = expanded
        elseif table.variables != tables[1].variables
            throw(
                RastroError(
                    "selected parameters in $(repr(path)) do not match $(repr(paths[1]))",
                ),
            )
        end
        push!(tables, table)
    end
    labels = resolve_labels(config.labels, tables[1], expanded_ref)
    truths = resolve_truths(config.truths, tables[1], expanded_ref)
    return corner_figure(tables, specs, labels, truths, config.style)
end

"""
    corner(files, output; config=PlotConfig(), group="posterior", vars=String[])

Draw a corner plot of `group` from each InferenceData file and save it to
`output`. Pass more than one file to overlay the posteriors. The extension of
`output` selects PDF, PNG, or SVG. Non-empty `vars` replaces `config.vars`.
"""
function corner(
        files::AbstractVector{<:AbstractString},
        output::AbstractString;
        config::PlotConfig = PlotConfig(),
        group::AbstractString = "posterior",
        vars::AbstractVector{<:AbstractString} = String[],
    )
    isempty(files) && throw(RastroError("corner needs at least one InferenceData file"))
    paths = String[check_nc(file) for file in files]
    figure = render_corner(
        paths,
        config;
        group = String(strip(String(group))),
        vars = String.(vars),
    )
    return save_figure(output, figure; px_per_unit = config.style.px_per_unit)
end
