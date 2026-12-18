# Repository guidance

- Rastro.jl is a Julia 1.12 package and `rastro` command-line app. It plots
  MCMC chains from ArviZ InferenceData NetCDF files. `docs/src/index.md` is the
  contract and must stay in sync with the README and the CLI help.
- `corner` overlays one or more files with PairPlots. `trace` draws chain
  traces and a marginal density per chain with CairoMakie. Both read `.nc`
  groups through InferenceObjects and NCDatasets, by dimension name, so Julia
  `(draw, chain)` files and Python ArviZ `(chain, draw)` files are both valid.
- Configuration is a `PlotConfig` built with `StructUtils.make` from TOML or
  JSON. Unknown fields and unknown parameters are errors. Do not silently drop
  them.
- The testable entry point is `julia_main`. `@main` only forwards to it, so
  tests must not call `@main` (that is the process entry point).
- Use Julia-style docstrings on public APIs, Runic formatting, and Conventional
  Commits.
- Run `Pkg.test()` for changes and add a regression test with every fix.
- Use a non-main branch and open a focused pull request when a remote is configured.
- JET is not part of the test suite: the CairoMakie and PairPlots stack does
  not pass a package-level JET check. The minimum-dependency CI job is omitted
  for the same stack; Makie and NCDatasets downgrades are not a reliable signal.

## Releasing

- Bump `version` in `Project.toml` and finalize `CHANGELOG.md` in a pull request.
  For `0.x`, breaking changes and new features bump the minor version; fixes bump the patch.
- After the bump merges to `main`, trigger Registrator with a commit comment on the
  merge commit: `@JuliaRegistrator register`. Pull request comments do not trigger it.
- For a breaking release, add `Release notes:` with a `## Breaking changes` section
  explaining the break and the upgrade path, and link the changelog. AutoMerge rejects
  breaking registrations without release notes. To fix a failed registration, retrigger
  Registrator on the same commit with notes; do not change the version.
- Do not tag manually. TagBot (`.github/workflows/TagBot.yml`) creates the git tag and
  GitHub release after the registry pull request merges. It needs the repo workflow
  permissions set to read and write.
