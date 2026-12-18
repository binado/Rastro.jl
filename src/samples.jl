"""
    SampleTable(variables, chain, draw, columns)

Aligned posterior draws for the selected columns.

`variables` is the plot order. `chain` and `draw` identify each row, and
`columns` maps a column name to those rows. Scalar parameters keep their
variable name. Extra dimensions become `name[dim=value, ...]` columns.
"""
struct SampleTable
    variables::Vector{Symbol}
    chain::Vector{Int}
    draw::Vector{Int}
    columns::Dict{Symbol, Vector{Float64}}
end

struct Expanded
    variables::Vector{Symbol}
    columns_of::Dict{Symbol, Vector{Symbol}}
    chain::Vector{Int}
    draw::Vector{Int}
    columns::Dict{Symbol, Vector{Union{Missing, Float64}}}
    rejected::Dict{Symbol, String}
end

"""
    load_samples(path; group="posterior", vars=String[]) -> SampleTable

Load real-valued draws from an ArviZ InferenceData `.nc` file.

`group` selects the NetCDF group. `vars` selects parameters in order; each name
may be a variable (`theta`) or one expanded column (`theta[school=A]`). An empty
`vars` keeps every plottable column. A row is omitted only when a selected
column is missing or non-finite. Unknown names, missing groups, and
variables without `chain` and `draw` dimensions raise [`RastroError`](@ref).
"""
function load_samples(
        path::AbstractString;
        group::AbstractString = "posterior",
        vars = String[],
    )
    expanded = load_expanded(check_nc(path), String(group))
    return select_samples(expanded, normalize_names(vars))
end

function check_nc(path::AbstractString)
    stripped = String(strip(String(path)))
    isempty(stripped) && throw(RastroError("file path is empty"))
    lowercase(splitext(stripped)[2]) == ".nc" ||
        throw(RastroError("expected a .nc file, got $(repr(path))"))
    isfile(stripped) || throw(RastroError("file not found: $stripped"))
    return stripped
end

function load_expanded(path::AbstractString, group::AbstractString)
    isempty(strip(group)) && throw(RastroError("group name is empty"))
    idata = read_inference_data(path)
    group_name = Symbol(strip(group))
    available = collect(Symbol, propertynames(idata))
    group_name in available || throw(
        RastroError(
            "group $(repr(group)) was not found. Available groups: $(join(available, ", ")).",
        ),
    )
    return expand_dataset(idata[group_name], String(group_name))
end

function read_inference_data(path::AbstractString)
    # Loading NCDatasets defines InferenceObjects.from_netcdf for `.nc` paths.
    _ = NCDatasets.NCDataset
    try
        return from_netcdf(path)
    catch err
        throw(
            RastroError(
                "could not read InferenceData from $(repr(path)): $(sprint(showerror, err))",
            ),
        )
    end
end

function expand_dataset(dataset, group::AbstractString)
    variables = Symbol[]
    columns_of = Dict{Symbol, Vector{Symbol}}()
    raw_columns = Dict{Symbol, Vector{Union{Missing, Float64}}}()
    rejected = Dict{Symbol, String}()
    chain = Int[]
    draw = Int[]
    for var_name in collect(Symbol, keys(dataset))
        if var_name === :chain || var_name === :draw
            rejected[var_name] = "the names chain and draw are reserved"
            continue
        end
        array = dataset[var_name]
        reason = rejection_reason(array)
        if reason !== nothing
            rejected[var_name] = reason
            continue
        end
        chains, draws, pairs = expand_variable(array, var_name)
        if isempty(chain)
            chain = chains
            draw = draws
        elseif chain != chains || draw != draws
            throw(
                RastroError(
                    "variable $var_name has (chain, draw) coordinates that do not match the other variables in group $group",
                ),
            )
        end
        column_names = Symbol[]
        for (column_name, values) in pairs
            if haskey(raw_columns, column_name)
                throw(RastroError("column name collision: $column_name"))
            end
            raw_columns[column_name] = values
            push!(column_names, column_name)
        end
        columns_of[var_name] = column_names
        push!(variables, var_name)
    end
    isempty(variables) && throw(
        RastroError(
            "group $group has no real-valued variables with chain and draw dimensions",
        ),
    )
    chain, draw, columns = sort_samples(chain, draw, raw_columns)
    return Expanded(variables, columns_of, chain, draw, columns, rejected)
end

function rejection_reason(array::AbstractArray)
    sample_type = Base.nonmissingtype(eltype(array))
    if !(sample_type <: Real) || sample_type <: Bool
        return "element type $sample_type is not a real number"
    end
    dim_names = Symbol.(DimensionalData.name.(DimensionalData.dims(array)))
    n_chain = count(isequal(:chain), dim_names)
    n_draw = count(isequal(:draw), dim_names)
    if n_chain != 1 || n_draw != 1
        return "it needs exactly one chain dimension and one draw dimension"
    end
    return nothing
end

function expand_variable(array, var_name::Symbol)
    dimensions = DimensionalData.dims(array)
    dim_names = Symbol.(DimensionalData.name.(dimensions))
    chain_dim = only(findall(isequal(:chain), dim_names))
    draw_dim = only(findall(isequal(:draw), dim_names))
    extra_dims = findall(name -> name !== :chain && name !== :draw, dim_names)
    chain_values = [
        integer_coord(value, "chain") for
            value in coordinate_values(array, chain_dim, dimensions[chain_dim])
    ]
    draw_values = [
        integer_coord(value, "draw") for
            value in coordinate_values(array, draw_dim, dimensions[draw_dim])
    ]
    isempty(chain_values) && throw(RastroError("variable $var_name contains no chains"))
    isempty(draw_values) && throw(RastroError("variable $var_name contains no draws"))
    chains = Int[]
    draws = Int[]
    for chain_index in eachindex(chain_values), draw_index in eachindex(draw_values)
        push!(chains, chain_values[chain_index])
        push!(draws, draw_values[draw_index])
    end
    extra_names = dim_names[extra_dims]
    extra_coordinates = [
        coordinate_values(array, dim, dimensions[dim]) for dim in extra_dims
    ]
    extra_positions = zeros(Int, length(dim_names))
    for (position, dim) in enumerate(extra_dims)
        extra_positions[dim] = position
    end
    columns = Pair{Symbol, Vector{Union{Missing, Float64}}}[]
    for combination in index_combinations(Tuple(length(values) for values in extra_coordinates))
        coordinate_labels = map(getindex, extra_coordinates, combination)
        column_name = parameter_column(var_name, extra_names, coordinate_labels)
        values = Union{Missing, Float64}[]
        for chain_index in eachindex(chain_values), draw_index in eachindex(draw_values)
            indices = ntuple(length(dim_names)) do dim
                if dim == chain_dim
                    return chain_index
                elseif dim == draw_dim
                    return draw_index
                else
                    return combination[extra_positions[dim]]
                end
            end
            push!(values, sample_value(array[indices...]))
        end
        push!(columns, column_name => values)
    end
    return chains, draws, columns
end

# Dimension coordinates follow the NetCDF dimension name, so both the Julia
# `(draw, chain)` layout and the Python ArviZ `(chain, draw)` layout load.
function coordinate_values(array, dim_index::Integer, dim)
    n = size(array, dim_index)
    lookup = DimensionalData.lookup(dim)
    if lookup isa DimensionalData.Lookups.NoLookup
        return collect(1:n)
    end
    values = collect(DimensionalData.val(lookup))
    length(values) == n || throw(
        RastroError(
            "dimension $(DimensionalData.name(dim)) has $(length(values)) coordinates and length $n",
        ),
    )
    return values
end

function integer_coord(value, label)
    if value isa Integer && !(value isa Bool)
        return Int(value)
    elseif value isa Real && isfinite(value) && isinteger(value)
        return Int(value)
    else
        throw(RastroError("$label coordinate $(repr(value)) is not an integer"))
    end
end

function sample_value(value)::Union{Missing, Float64}
    ismissing(value) && return missing
    number = Float64(value)
    return isfinite(number) ? number : missing
end

function parameter_column(var_name::Symbol, dim_names, coordinate_labels)
    isempty(dim_names) && return var_name
    inside = join(
        ("$dim=$value" for (dim, value) in zip(dim_names, coordinate_labels)),
        ", ",
    )
    return Symbol("$(var_name)[$inside]")
end

function index_combinations(sizes::Tuple)
    combinations = Tuple[]
    function visit(prefix, dim_index)
        if dim_index > length(sizes)
            push!(combinations, prefix)
            return nothing
        end
        for index in 1:sizes[dim_index]
            visit((prefix..., index), dim_index + 1)
        end
        return nothing
    end
    visit((), 1)
    return combinations
end

function finish_columns(
        chain::AbstractVector{<:Integer},
        draw::AbstractVector{<:Integer},
        raw_columns,
    )
    n = length(chain)
    keep = trues(n)
    for values in values(raw_columns)
        for (index, value) in enumerate(values)
            ismissing(value) && (keep[index] = false)
        end
    end
    any(keep) || throw(RastroError("no finite samples remain"))
    kept_chain = chain[keep]
    kept_draw = draw[keep]
    kept = Dict{Symbol, Vector{Float64}}()
    for (name, column) in raw_columns
        output = Float64[]
        sizehint!(output, count(keep))
        for (index, value) in enumerate(column)
            keep[index] || continue
            push!(output, value::Float64)
        end
        kept[name] = output
    end
    return sort_samples(kept_chain, kept_draw, kept)
end

function sort_samples(
        chain::AbstractVector{<:Integer},
        draw::AbstractVector{<:Integer},
        columns::AbstractDict{Symbol},
    )
    order = sortperm(collect(zip(chain, draw)))
    sorted_chain = chain[order]
    sorted_draw = draw[order]
    allunique(zip(sorted_chain, sorted_draw)) ||
        throw(RastroError("duplicate (chain, draw) samples"))
    sorted = empty(columns)
    for (name, values) in columns
        sorted[name] = values[order]
    end
    return sorted_chain, sorted_draw, sorted
end

function select_samples(expanded::Expanded, requested::Vector{String})
    chosen = Symbol[]
    if isempty(requested)
        for var_name in expanded.variables
            append!(chosen, expanded.columns_of[var_name])
        end
    else
        for name in requested
            sym = Symbol(name)
            if haskey(expanded.rejected, sym)
                throw(
                    RastroError(
                        "parameter $(repr(name)) cannot be plotted: $(expanded.rejected[sym])",
                    ),
                )
            elseif haskey(expanded.columns_of, sym)
                append!(chosen, expanded.columns_of[sym])
            elseif haskey(expanded.columns, sym)
                push!(chosen, sym)
            else
                throw(RastroError(unknown_parameter(name, expanded)))
            end
        end
    end
    isempty(chosen) && throw(RastroError("no parameters selected"))
    allunique(chosen) || throw(
        RastroError("parameter selection contains duplicates: $(join(chosen, ", "))"),
    )
    subset = Dict{Symbol, Vector{Union{Missing, Float64}}}(
        name => expanded.columns[name] for name in chosen
    )
    chain, draw, columns = finish_columns(expanded.chain, expanded.draw, subset)
    return SampleTable(chosen, chain, draw, columns)
end

function unknown_parameter(name::AbstractString, expanded::Expanded)
    column_names = String[]
    for var_name in expanded.variables
        for column in expanded.columns_of[var_name]
            push!(column_names, string(column))
        end
    end
    variables = isempty(expanded.variables) ? "(none)" : join(expanded.variables, ", ")
    columns = isempty(column_names) ? "(none)" : join(column_names, ", ")
    message = "parameter $(repr(name)) was not found. Variables: $variables. Columns: $columns."
    if !isempty(expanded.rejected)
        skipped = join(
            (
                "$var ($(expanded.rejected[var]))" for
                    var in sort!(collect(keys(expanded.rejected)))
            ),
            "; ",
        )
        message *= " Not plotted: $skipped."
    end
    return message
end

function resolve_column(name::AbstractString, table::SampleTable, expanded::Expanded)
    sym = Symbol(strip(name))
    if sym in table.variables
        return sym
    elseif haskey(expanded.columns_of, sym)
        columns = expanded.columns_of[sym]
        selected = filter(column -> column in table.variables, columns)
        if length(columns) == 1
            return isempty(selected) ? nothing : only(columns)
        elseif isempty(selected)
            return nothing
        else
            throw(
                RastroError(
                    "parameter $(repr(name)) expands to $(join(columns, ", ")); name one column",
                ),
            )
        end
    elseif haskey(expanded.columns, sym)
        return nothing
    elseif haskey(expanded.rejected, sym)
        throw(
            RastroError(
                "parameter $(repr(name)) cannot be plotted: $(expanded.rejected[sym])",
            ),
        )
    else
        throw(RastroError(unknown_parameter(name, expanded)))
    end
end

function resolve_labels(labels, table::SampleTable, expanded::Expanded)
    resolved = Dict{Symbol, Any}()
    for (key, value) in labels
        column = resolve_column(key, table, expanded)
        column === nothing && continue
        haskey(resolved, column) && throw(RastroError("duplicate label for $column"))
        resolved[column] = display_text(value)
    end
    return resolved
end

function resolve_truths(truths, table::SampleTable, expanded::Expanded)
    resolved = Dict{Symbol, Float64}()
    for (key, value) in truths
        column = resolve_column(key, table, expanded)
        column === nothing && continue
        haskey(resolved, column) && throw(RastroError("duplicate truth for $column"))
        resolved[column] = Float64(value)
    end
    return resolved
end

function columns_namedtuple(table::SampleTable)
    names = Tuple(table.variables)
    values = Tuple(table.columns[name] for name in table.variables)
    return NamedTuple{names}(values)
end
