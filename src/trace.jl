function marginal_density(values::AbstractVector{<:Real}; ngrid::Int = 256)
    samples = Float64[value for value in values if isfinite(value)]
    isempty(samples) && throw(RastroError("parameter has no finite samples"))
    lo, hi = extrema(samples)
    if length(samples) == 1 || lo == hi
        pad = lo == 0 ? 1.0 : max(abs(lo) * 0.05, 1.0e-3)
        grid = collect(range(lo - pad, hi + pad; length = ngrid))
        density = zeros(ngrid)
        density[argmin(abs.(grid .- lo))] = 1.0
        return grid, density
    end
    sigma = sample_std(samples)
    iqr = sample_iqr(samples)
    scale = iqr == 0 ? sigma : min(sigma, iqr / 1.34)
    bandwidth = max(0.9 * scale * length(samples)^(-0.2), eps(Float64))
    grid = collect(range(lo - 3 * bandwidth, hi + 3 * bandwidth; length = ngrid))
    scale_factor = 1 / (length(samples) * bandwidth * sqrt(2π))
    density = map(grid) do point
        total = 0.0
        for sample in samples
            z = (point - sample) / bandwidth
            total += exp(-0.5 * z * z)
        end
        return total * scale_factor
    end
    return grid, density
end

function sample_std(values::AbstractVector{<:Real})
    n = length(values)
    n > 1 || return 0.0
    mean = sum(values) / n
    return sqrt(sum(value -> (value - mean)^2, values) / (n - 1))
end

function sample_iqr(values::AbstractVector{<:Real})
    ordered = sort(values)
    return sample_quantile(ordered, 0.75) - sample_quantile(ordered, 0.25)
end

function sample_quantile(sorted::AbstractVector{<:Real}, probability::Real)
    n = length(sorted)
    position = 1 + (n - 1) * probability
    lo = floor(Int, position)
    hi = ceil(Int, position)
    lo == hi && return sorted[lo]
    fraction = position - lo
    return sorted[lo] * (1 - fraction) + sorted[hi] * fraction
end

function trace_figure(table::SampleTable, spec::SeriesSpec, labels, truths, style::StyleConfig)
    variables = table.variables
    isempty(variables) && throw(RastroError("no parameters selected"))
    figure = CairoMakie.Figure(;
        size = (style.width, style.height),
        fontsize = style.fontsize,
        backgroundcolor = parse_color(style.background),
    )
    spec.named && CairoMakie.Label(figure[0, 1:2], spec.name; font = :bold, tellwidth = false)
    chain_ids = unique(table.chain)
    palette = CairoMakie.Makie.wong_colors()
    legend_axis = nothing
    n_rows = length(variables)
    for (row, var_name) in enumerate(variables)
        last = row == n_rows
        ylabel = get(labels, var_name, string(var_name))
        ax_trace = CairoMakie.Axis(
            figure[row, 1];
            ylabel,
            xlabel = last ? "draw" : "",
            xgridvisible = false,
            ygridvisible = false,
        )
        ax_density = CairoMakie.Axis(
            figure[row, 2];
            xlabel = last ? "density" : "",
            yticklabelsvisible = false,
            xgridvisible = false,
            ygridvisible = false,
        )
        CairoMakie.linkyaxes!(ax_trace, ax_density)
        for (index, chain_id) in enumerate(chain_ids)
            rows = findall(isequal(chain_id), table.chain)
            rows = rows[sortperm(table.draw[rows])]
            color = palette[mod1(index, length(palette))]
            CairoMakie.lines!(
                ax_trace,
                table.draw[rows],
                table.columns[var_name][rows];
                color,
                linewidth = style.linewidth,
                label = "chain $chain_id",
            )
            grid, density = marginal_density(table.columns[var_name][rows])
            CairoMakie.lines!(
                ax_density,
                density,
                grid;
                color,
                linewidth = style.linewidth,
            )
        end
        if haskey(truths, var_name)
            CairoMakie.hlines!(
                ax_trace,
                [truths[var_name]];
                color = :black,
                linestyle = :dash,
                linewidth = 1,
            )
            CairoMakie.hlines!(
                ax_density,
                [truths[var_name]];
                color = :black,
                linestyle = :dash,
                linewidth = 1,
            )
        end
        CairoMakie.xlims!(ax_density, low = 0)
        if !last
            CairoMakie.hidexdecorations!(ax_trace; grid = false, ticks = false)
            CairoMakie.hidexdecorations!(ax_density; grid = false, ticks = false)
        end
        row == 1 && (legend_axis = ax_trace)
    end
    if length(chain_ids) > 1 && legend_axis !== nothing
        CairoMakie.axislegend(legend_axis; position = :rt, framevisible = false)
    end
    CairoMakie.colgap!(figure.layout, 12)
    CairoMakie.rowgap!(figure.layout, 8)
    return figure
end

function render_trace(
        path::String,
        config::PlotConfig;
        group::AbstractString,
        vars::Vector{String},
    )
    requested = requested_variables(vars, config)
    expanded = load_expanded(path, group)
    table = select_samples(expanded, requested)
    spec = only(series_specs([path], config))
    labels = resolve_labels(config.labels, table, expanded)
    truths = resolve_truths(config.truths, table, expanded)
    return trace_figure(table, spec, labels, truths, config.style)
end

"""
    trace(file, output; config=PlotConfig(), group="posterior", vars=String[])

Draw one row per selected parameter, with chain traces beside marginal
densities, and save the figure to `output`. The extension selects PDF, PNG, or
SVG. Non-empty `vars` replaces `config.vars`.
"""
function trace(
        file::AbstractString,
        output::AbstractString;
        config::PlotConfig = PlotConfig(),
        group::AbstractString = "posterior",
        vars::AbstractVector{<:AbstractString} = String[],
    )
    path = check_nc(file)
    figure = render_trace(
        path,
        config;
        group = String(strip(String(group))),
        vars = String.(vars),
    )
    return save_figure(output, figure; px_per_unit = config.style.px_per_unit)
end
