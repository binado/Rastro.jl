# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- Non-finite samples in parameters that are not plotted no longer drop draws from the selected parameters.
- `--vars` keeps commas inside brackets, so a name such as `matrix[feature=x, class=A]` selects one column.

### Added

- `rastro corner` and `rastro trace` commands for ArviZ InferenceData NetCDF files.
- TOML and JSON configuration for labels, truths, parameter order, series style, and figure size.
- Corner plots via PairPlots, including overlaid posteriors, and trace plots with per-chain marginal densities.
- PDF, PNG, and SVG output selected by the output extension.
