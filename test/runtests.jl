using Aqua
using CairoMakie: Axis, Makie
using InferenceObjects: from_namedtuple, to_netcdf
using NCDatasets: NCDataset, defDim, defGroup, defVar
using Rastro
using Test

function capture_main(args)
    stdout_pipe = Pipe()
    stderr_pipe = Pipe()
    code = redirect_stdio(; stdout = stdout_pipe, stderr = stderr_pipe) do
        return julia_main(args)
    end
    close(stdout_pipe.in)
    close(stderr_pipe.in)
    return code, read(stdout_pipe.out, String), read(stderr_pipe.out, String)
end

function write_posterior(path; shift = 0.0, draws = 40, chains = 2)
    mu = [shift + draw + 10 * chain for draw in 1:draws, chain in 1:chains]
    sigma = [1.0 + 0.01 * draw + 0.1 * chain for draw in 1:draws, chain in 1:chains]
    theta = [
        shift + school + 0.01 * draw + 0.1 * chain for draw in 1:draws,
            chain in 1:chains, school in 1:2
    ]
    idata = from_namedtuple(
        (; mu, sigma, theta);
        prior = (mu = mu .+ 5, sigma = sigma, theta = theta .+ 5),
        observed_data = (y = collect(1.0:3.0),),
        dims = (theta = [:school],),
        coords = (school = ["A", "B"],),
    )
    to_netcdf(idata, path)
    return path
end

function write_chain_major(path)
    NCDataset(path, "c") do root
        group = defGroup(root, "posterior")
        defDim(group, "chain", 2)
        defDim(group, "draw", 4)
        chain = defVar(group, "chain", Int32, ("chain",))
        draw = defVar(group, "draw", Int32, ("draw",))
        chain[:] = Int32[2, 5]
        draw[:] = Int32[1, 2, 3, 4]
        mu = defVar(group, "mu", Float64, ("chain", "draw"))
        mu[1, :] = [NaN, 2.0, 3.0, 4.0]
        mu[2, :] = [10.0, 20.0, 30.0, 40.0]
    end
    return path
end

function write_unrelated_nan(path)
    NCDataset(path, "c") do root
        group = defGroup(root, "posterior")
        defDim(group, "chain", 2)
        defDim(group, "draw", 2)
        chain = defVar(group, "chain", Int32, ("chain",))
        draw = defVar(group, "draw", Int32, ("draw",))
        chain[:] = Int32[1, 2]
        draw[:] = Int32[1, 2]
        mu = defVar(group, "mu", Float64, ("chain", "draw"))
        mu[1, :] = [10.0, 20.0]
        mu[2, :] = [30.0, 40.0]
        theta = defVar(group, "theta", Float64, ("chain", "draw"))
        theta[1, :] = [NaN, NaN]
        theta[2, :] = [NaN, NaN]
        eta = defVar(group, "eta", Float64, ("chain", "draw"))
        eta[1, :] = [1.0, NaN]
        eta[2, :] = [3.0, 4.0]
    end
    return path
end

function write_matrix(path)
    matrix = reshape(collect(101.0:124.0), 3, 2, 2, 2)
    idata = from_namedtuple(
        (; matrix);
        dims = (matrix = [:feature, :class],),
        coords = (feature = ["x", "y"], class = ["A", "B"]),
    )
    to_netcdf(idata, path)
    return path
end

function small_style()
    return PlotConfig(;
        style = StyleConfig(; width = 420, height = 420, px_per_unit = 1.0, fontsize = 10.0),
    )
end

function file_is_format(path, extension)
    bytes = read(path)
    @test length(bytes) > 0
    if extension == ".png"
        @test bytes[1:8] == UInt8[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]
        @test filesize(path) > 1_000
    elseif extension == ".pdf"
        @test startswith(String(bytes[1:min(end, 8)]), "%PDF")
    elseif extension == ".svg"
        @test occursin("<svg", String(bytes))
    else
        error("unexpected extension $extension")
    end
    return nothing
end

@testset "Rastro" begin
    @testset "CLI" begin
        code, out, err = capture_main(String[])
        @test code == 0
        @test occursin("corner", out)
        @test occursin("trace", out)
        @test isempty(err)

        code, out, err = capture_main(["--help"])
        @test code == 0
        @test occursin("corner", out)
        @test occursin("trace", out)
        @test isempty(err)

        code, out, err = capture_main(["-h"])
        @test code == 0
        @test occursin("corner", out)
        @test occursin("trace", out)

        for command in ("corner", "trace")
            code, out, err = capture_main([command, "--help"])
            @test code == 0
            @test occursin("--output", out)
            @test occursin("--config", out)
            @test occursin("--group", out)
            @test occursin("--vars", out)
            @test isempty(err)
        end

        code, out, err = capture_main(["corner"])
        @test code == 2
        @test occursin("missing required argument", err)

        code, out, err = capture_main(["trace"])
        @test code == 2
        @test occursin("missing required argument", err)

        code, out, err = capture_main(["missing"])
        @test code == 2
        @test occursin("rastro:", err)
    end

    @testset "config" begin
        empty_config = mktempdir() do directory
            path = joinpath(directory, "empty.toml")
            write(path, "\n")
            return load_config(path)
        end
        @test empty_config == PlotConfig()

        toml = """
        vars = ["sigma", "mu"]

        [labels]
        mu = "\$\\\\mu\$"
        sigma = "scale"

        [truths]
        mu = 0
        sigma = 1.5

        [[series]]
        name = "control"
        color = "#1f77b4"

        [[series]]
        name = "treatment"
        color = "darkorange"

        [style]
        width = 640
        height = 480
        px_per_unit = 2
        fontsize = 14
        background = "white"
        linewidth = 1.5
        """
        json = """
        {
          "vars": ["sigma", "mu"],
          "labels": {"mu": "\$\\\\mu\$", "sigma": "scale"},
          "truths": {"mu": 0, "sigma": 1.5},
          "series": [
            {"name": "control", "color": "#1f77b4"},
            {"name": "treatment", "color": "darkorange"}
          ],
          "style": {
            "width": 640,
            "height": 480,
            "px_per_unit": 2,
            "fontsize": 14,
            "background": "white",
            "linewidth": 1.5
          }
        }
        """
        mktempdir() do directory
            toml_path = joinpath(directory, "plot.toml")
            json_path = joinpath(directory, "plot.json")
            write(toml_path, toml)
            write(json_path, json)
            from_toml = load_config(toml_path)
            from_json = load_config(json_path)
            @test from_toml == from_json
            @test from_toml.vars == ["sigma", "mu"]
            @test from_toml.labels["mu"] == "\$\\mu\$"
            @test from_toml.truths["mu"] == 0.0
            @test from_toml.truths["sigma"] == 1.5
            @test from_toml.series[1] == SeriesConfig(; name = "control", color = "#1f77b4")
            @test from_toml.series[2].name == "treatment"
            @test from_toml.style.width == 640
            @test from_toml.style.height == 480
            @test from_toml.style.px_per_unit == 2.0
            @test from_toml.style.fontsize == 14.0
            @test from_toml.style.linewidth == 1.5
            @test Rastro.display_text(from_toml.labels["mu"]) isa Makie.LaTeXString
            @test Rastro.display_text(from_toml.labels["sigma"]) == "scale"

            write(joinpath(directory, "notes.txt"), "vars = []\n")
            @test_throws RastroError load_config(joinpath(directory, "notes.txt"))
            @test_throws RastroError load_config(joinpath(directory, "missing.toml"))

            write(joinpath(directory, "bad.toml"), "vars = [\n")
            @test_throws RastroError load_config(joinpath(directory, "bad.toml"))
            write(joinpath(directory, "bad.json"), "{")
            @test_throws RastroError load_config(joinpath(directory, "bad.json"))

            write(joinpath(directory, "unknown.toml"), "theme = \"dark\"\n")
            err = try
                load_config(joinpath(directory, "unknown.toml"))
            catch exception
                exception
            end
            @test err isa RastroError
            @test occursin("theme", err.message)

            write(joinpath(directory, "zero.toml"), "[style]\nwidth = 0\n")
            @test_throws RastroError load_config(joinpath(directory, "zero.toml"))
            write(joinpath(directory, "color.toml"), "[style]\nbackground = \"not-a-color\"\n")
            @test_throws RastroError load_config(joinpath(directory, "color.toml"))
            write(
                joinpath(directory, "dup.toml"),
                "[[series]]\nname = \"a\"\n[[series]]\nname = \"a\"\n",
            )
            @test_throws RastroError load_config(joinpath(directory, "dup.toml"))
            write(joinpath(directory, "vars.toml"), "vars = [\"mu\", \"mu\"]\n")
            @test_throws RastroError load_config(joinpath(directory, "vars.toml"))
            write(joinpath(directory, "label.toml"), "[labels]\nmu = 1\n")
            @test_throws RastroError load_config(joinpath(directory, "label.toml"))
        end
    end

    @testset "samples" begin
        mktempdir() do directory
            path = write_posterior(joinpath(directory, "posterior.nc"); draws = 4, chains = 2)
            samples = load_samples(path; vars = ["mu"])
            @test samples.variables == [:mu]
            @test samples.chain == [1, 1, 1, 1, 2, 2, 2, 2]
            @test samples.draw == [1, 2, 3, 4, 1, 2, 3, 4]
            @test samples.columns[:mu] ==
                [1 + 10, 2 + 10, 3 + 10, 4 + 10, 1 + 20, 2 + 20, 3 + 20, 4 + 20]

            ordered = load_samples(path; vars = ["sigma", "mu"])
            @test ordered.variables == [:sigma, :mu]

            theta = load_samples(path; vars = ["theta"])
            @test theta.variables == [
                Symbol("theta[school=A]"),
                Symbol("theta[school=B]"),
            ]
            one = load_samples(path; vars = ["theta[school=B]"])
            @test one.variables == [Symbol("theta[school=B]")]
            @test one.columns[Symbol("theta[school=B]")][1] == 2 + 0.01 + 0.1

            prior = load_samples(path; group = "prior", vars = ["mu"])
            @test prior.columns[:mu][1] == samples.columns[:mu][1] + 5

            err = try
                load_samples(path; group = "missing")
            catch exception
                exception
            end
            @test err isa RastroError
            @test occursin("posterior", err.message)

            err = try
                load_samples(path; vars = ["missing"])
            catch exception
                exception
            end
            @test err isa RastroError
            @test occursin("not found", err.message)
            @test occursin("mu", err.message)

            err = try
                load_samples(path; group = "observed_data")
            catch exception
                exception
            end
            @test err isa RastroError
            @test occursin("chain", err.message)

            @test_throws RastroError load_samples(path; vars = ["mu", "mu"])
            @test_throws RastroError load_samples(joinpath(directory, "nope.nc"))
            @test_throws RastroError load_samples(joinpath(directory, "notes.txt"))

            raw = write_chain_major(joinpath(directory, "chain-major.nc"))
            loaded = load_samples(raw)
            @test loaded.chain == [2, 2, 2, 5, 5, 5, 5]
            @test loaded.draw == [2, 3, 4, 1, 2, 3, 4]
            @test loaded.columns[:mu] == [2.0, 3.0, 4.0, 10.0, 20.0, 30.0, 40.0]

            matrix = write_matrix(joinpath(directory, "matrix.nc"))
            wide = load_samples(matrix)
            @test wide.variables == [
                Symbol("matrix[feature=x, class=A]"),
                Symbol("matrix[feature=x, class=B]"),
                Symbol("matrix[feature=y, class=A]"),
                Symbol("matrix[feature=y, class=B]"),
            ]
            @test wide.columns[Symbol("matrix[feature=x, class=A]")] == collect(101.0:106.0)
            @test wide.columns[Symbol("matrix[feature=y, class=B]")] == collect(119.0:124.0)

            @test Rastro.normalize_names(
                [
                    "mu, sigma",
                    "matrix[feature=x, class=A],matrix[feature=y, class=B]",
                ]
            ) == [
                "mu",
                "sigma",
                "matrix[feature=x, class=A]",
                "matrix[feature=y, class=B]",
            ]
            column = "matrix[feature=x, class=A]"
            selected = load_samples(matrix; vars = ["$column,matrix[feature=y, class=B]"])
            @test selected.variables == [
                Symbol("matrix[feature=x, class=A]"),
                Symbol("matrix[feature=y, class=B]"),
            ]
            code, out, err = capture_main(
                [
                    "corner",
                    matrix,
                    "-o",
                    joinpath(directory, "column.png"),
                    "--vars",
                    column,
                ]
            )
            @test code == 0
            @test !occursin("not found", err)
            @test !occursin("rastro:", err)
            file_is_format(joinpath(directory, "column.png"), ".png")

            nan_path = write_unrelated_nan(joinpath(directory, "nan.nc"))
            kept = load_samples(nan_path; vars = ["mu"])
            @test kept.chain == [1, 1, 2, 2]
            @test kept.draw == [1, 2, 1, 2]
            @test kept.columns[:mu] == [10.0, 20.0, 30.0, 40.0]
            paired = load_samples(nan_path; vars = ["mu", "eta"])
            @test paired.chain == [1, 2, 2]
            @test paired.draw == [1, 1, 2]
            @test paired.columns[:mu] == [10.0, 30.0, 40.0]
            @test paired.columns[:eta] == [1.0, 3.0, 4.0]
            @test_throws RastroError load_samples(nan_path; vars = ["theta"])
            @test_throws RastroError load_samples(nan_path)
        end
    end

    @testset "plots" begin
        mktempdir() do directory
            control = write_posterior(joinpath(directory, "control.nc"); shift = 0.0)
            treatment = write_posterior(joinpath(directory, "treatment.nc"); shift = 3.0)
            config = PlotConfig(;
                labels = Dict("mu" => "\$\\mu\$", "sigma" => "scale"),
                truths = Dict("mu" => 12.0, "sigma" => 1.2),
                vars = ["mu", "sigma"],
                series = [
                    SeriesConfig(; name = "control", color = "#1f77b4"),
                    SeriesConfig(; name = "treatment", color = "#ff7f0e"),
                ],
                style = StyleConfig(;
                    width = 480,
                    height = 480,
                    px_per_unit = 1.0,
                    fontsize = 11.0,
                    background = "white",
                    linewidth = 1.4,
                ),
            )
            figure = Rastro.render_corner(
                [control, treatment],
                config;
                group = "posterior",
                vars = String[],
            )
            labels = Any[]
            for block in figure.content
                block isa Axis || continue
                push!(labels, block.xlabel[])
                push!(labels, block.ylabel[])
            end
            @test any(label -> label isa Makie.LaTeXString, labels)
            @test any(label -> String(label) == "scale" || occursin("scale", string(label)), labels)

            png = joinpath(directory, "corner.png")
            pdf = joinpath(directory, "corner.pdf")
            svg = joinpath(directory, "corner.svg")
            @test corner([control], png; config = small_style(), vars = ["mu", "sigma"]) == png
            file_is_format(png, ".png")
            figure = Rastro.render_corner(
                [control],
                small_style();
                group = "posterior",
                vars = ["theta"],
            )
            Rastro.save_figure(pdf, figure; px_per_unit = 1)
            Rastro.save_figure(svg, figure; px_per_unit = 1)
            file_is_format(pdf, ".pdf")
            file_is_format(svg, ".svg")

            overlay = joinpath(directory, "overlay.png")
            @test corner([control, treatment], overlay; config) == overlay
            file_is_format(overlay, ".png")

            trace_path = joinpath(directory, "trace.png")
            @test trace(control, trace_path; config = small_style(), vars = ["mu", "sigma"]) ==
                trace_path
            file_is_format(trace_path, ".png")

            trace_figure = Rastro.render_trace(
                control,
                PlotConfig(;
                    labels = config.labels,
                    truths = config.truths,
                    series = [SeriesConfig(; name = "control", color = "#1f77b4")],
                    style = config.style,
                );
                group = "posterior",
                vars = ["mu"],
            )
            @test any(block -> block isa Axis, trace_figure.content)

            @test_throws RastroError corner(
                [control],
                joinpath(directory, "bad.txt");
                vars = ["mu"],
            )
            missing_out = joinpath(directory, "missing.png")
            @test_throws RastroError corner([control], missing_out; vars = ["nope"])
            @test !isfile(missing_out)
            @test_throws RastroError trace(control, trace_path; group = "nope")
            @test_throws RastroError corner(
                [control],
                overlay;
                config = PlotConfig(;
                    series = [
                        SeriesConfig(; name = "one"),
                        SeriesConfig(; name = "two"),
                    ],
                ),
            )

            code, out, err = capture_main(
                [
                    "corner",
                    control,
                    "-o",
                    joinpath(directory, "cli-corner.png"),
                    "--vars",
                    "mu,sigma",
                    "--group",
                    "posterior",
                ]
            )
            @test code == 0
            @test isempty(err)
            file_is_format(joinpath(directory, "cli-corner.png"), ".png")

            code, out, err = capture_main(
                [
                    "trace",
                    control,
                    "-o",
                    joinpath(directory, "cli-trace.svg"),
                    "-c",
                    let config_path = joinpath(directory, "cli.toml")
                        write(
                            config_path,
                            """
                            vars = ["mu"]
                            [style]
                            width = 400
                            height = 280
                            px_per_unit = 1
                            """,
                        )
                        config_path
                    end,
                ]
            )
            @test code == 0
            file_is_format(joinpath(directory, "cli-trace.svg"), ".svg")

            code, out, err = capture_main(
                [
                    "corner",
                    control,
                    "-o",
                    joinpath(directory, "bad-var.png"),
                    "--vars",
                    "missing",
                ]
            )
            @test code == 1
            @test occursin("rastro:", err)
            @test occursin("not found", err)
            @test !isfile(joinpath(directory, "bad-var.png"))

            grid, density = Rastro.marginal_density([1.0, 1.0, 1.0])
            @test length(grid) == length(density)
            @test all(isfinite, density)
            @test sum(density) > 0
            grid, density = Rastro.marginal_density([0.0, 1.0, 2.0, 3.0])
            @test all(isfinite, density)
            @test maximum(density) > 0
        end
    end

    @testset "Aqua" begin
        Aqua.test_all(Rastro; ambiguities = false, persistent_tasks = false)
    end
end
