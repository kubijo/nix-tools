# Changelog

Notable changes, newest first, following [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Pre-1.0, so a minor
release may carry a breaking change.

A `flake.lock` bump that moves a formatter's output is a minor release, not a chore — every consuming tree reformats, so
for this library `nix flake update` is a semantic change.

## [Unreleased]

## [0.17.0] - 2026-12-28

### Added

- Independent `format.cpp` and `format.csharp` options use a consumer-supplied clang-format with the LLVM and Microsoft
  styles.
- Formatter `extraIncludes` adds file patterns to the selected defaults or explicit `includes`.
- Kotlin projects can select ktlint or ktfmt for formatting and enable ktlint separately for linting, using their own
  JDK or tool package.
- Opt-in `format.properties` normalizes line endings in Java and Gradle `*.properties` files and preserves value
  whitespace.
- `format.robocop` and `lint.robocop` use a consumer-supplied Robocop to format and check Robot Framework suites and
  resources. Both accept a project `configFile`, which also invalidates the formatting cache when changed.
- `generated.<name>` declares a command and its output files. It excludes those files from formatting, checks freshness
  during lint and exposes a `generate-<name>` app. Kotlin style lint skips these outputs by default.

## [0.16.0] - 2026-12-16

### Added

- `format.ignoreFile.patterns` selects ignore files in the project source by repository-relative glob. For example,
  `"**/.gitignore"` selects the root and nested Git ignore files.

## [0.15.0] - 2026-12-16

### Added

- `format.ignoreFile.files` selects individual Git, Docker and npm ignore files by repository-relative path.

### Changed

- Updated Sift to 1.46.5, djLint to 1.54.9, and the Cachix Nix installer action to 32.1.1.
- Updated the Python lockfile to bracex 3.3, PyYAML 6.0.5, and wcmatch 13.0.1.

## [0.14.0] - 2026-12-08

### Changed

- Separated repository maintenance (`maintenance/`), distributed code and policies (`products/`), and tests.
- Moved development and release orchestration into strictly typed Python, using the locked uv2nix environment and Rich
  output. Release tags preserve Markdown headings in their notes.
- Downstream Python CLIs use Rich terminal detection and output. `NO_COLOR=1` takes precedence over `FORCE_COLOR`; use
  `TTY_COMPATIBLE=0` for plain output and `TTY_INTERACTIVE=0` to suppress progress.
- Development and test recipes now live under `just dev`, and releasing uses `just release tag LEVEL`. Bare
  `just validate` remains a shortcut for the development validation gate.
- `just dev outdated` now checks upstream releases of the supported tool packages as well as Nix inputs, Python
  dependencies, and GitHub Actions.
- Refreshed the pinned nixpkgs and Python lockfile without raising Python dependency minimums.
- Updated Sift to 1.45.1, debputy to 0.1.98, and the CI Nix installer action to 32.1.0.
- Updated Buf to 1.76.0, djLint to 1.54.5, PHPStan to 2.4.0, and SQLFluff to 4.6.0 through temporary package overrides
  that yield to nixpkgs once its versions catch up.
- Kept PyYAML stubs below 6.0.12.20261122 for compatibility with the pinned type checker.

## [0.13.0] - 2026-12-04

### Added

- Opt-in Sift formatting and linting for Emacs Lisp, Common Lisp, Scheme, and Racket. Emacs Lisp also supports optional
  native formatting, byte compilation, documentation checks, and package metadata linting.
- Emacs package outdated reports for Eask, Eldev, and package.el with configurable archives, priorities, and pins.
  Explicit ELPA release entries also support Nix-managed packages.

### Changed

- Refreshed pinned nixpkgs and updated the Biome schema to 2.6.8.

### Fixed

- Preserve the selected PHP runtime's configuration when running PHPStan on nixpkgs versions that enable Turbo.

## [0.12.0] - 2026-11-19

### Added

- Opt-in `lint.phpstan.projects` with explicit PHP runtimes and native configuration.

### Changed

- Refreshed Nix and Python dependencies, bumped nix-gritql to v0.7.0 and matched the Biome schema to 2.6.5.
- Raised Python dependency minimums to the resolved stable versions and disabled prereleases.

### Fixed

- CI runs on pull requests and master pushes, avoiding duplicate feature-branch runs and cross-event cancellations.

## [0.11.0] - 2026-10-31

### Added

- Named Nix outdated projects, with per-project attribution and partial failure reporting. All projects use the same
  provider-level lock filename.

### Changed

- Refreshed pinned nixpkgs, pyproject.nix, uv2nix, build-system packages, and the Python lockfile.
- Updated the CI checkout action to v7.0.1.
- Outdated reports mark relative `path:` flake inputs as skipped rather than unknown, so these inputs no longer cause an
  incomplete-report exit status.

### Fixed

- Fetch pinned debputy sources from Debian Snapshot so builds survive removal from Debian's rolling mirror.

## [0.10.0] - 2026-10-14

### Added

- Standalone `dirspec` package and app for TOML tree checks, metadata assertions, and annotated reports.

### Changed

- Coverage CLI parsing uses tyro; its recorder retains a bare-Python runtime.
- Refreshed nixpkgs, pyproject.nix, uv2nix, and the Python lockfile (MarkupSafe 3.0.4).
- Repository dependency checking now covers shared Python helpers and runnable examples.

## [0.9.0] - 2026-10-07

### Added

- Named projects for package-manager outdated providers, with per-project attribution, shared concurrency and partial
  failure reporting. Legacy root configuration remains supported.

### Changed

- Outdated JSON reports use schema 2, adding `project` to each row. The custom-adapter protocol remains schema 1.

## [0.8.0] - 2026-10-07

### Added

- Opt-in `lint.deptry.projects` and `lint.basedpyright.projects` for independent Python project checks, with pinned
  tooling, consumer configuration, coverage and outdated metadata.
- Optional basedpyright `reporter = "rich"` with relative file locations, terminal hyperlinks and plain-text fallback.

### Changed

- This repository uses basedpyright's `all` mode for Python helpers and tests, and deptry for outdated reporting.
- `just validate` runs local checks in one development shell before flake builds, reducing Nix overhead and output.
- Refreshed nixpkgs and Python build tooling; matched the Biome schema to its pin.

### Fixed

- Failed checker output retains terminal colors and respects `NO_COLOR`.

## [0.7.2] - 2026-10-03

### Added

- `just outdated` audits this checkout. Interactive reports show live progress and links to known public releases and
  refs.

### Changed

- Outdated reports use compact tables on terminals and terse plain text for pipes, CI and coding agents. `NO_COLOR` and
  `FORCE_COLOR` control styling; JSON output keeps its existing schema.

### Fixed

- GitHub quota and authentication failures retain actionable diagnostics through preflight. Every displayed finding code
  now has a definition.

## [0.7.1] - 2026-10-03

### Fixed

- GitHub Nix inputs pinned to version tags now check public tags directly, including repositories without GitHub
  Releases.

## [0.7.0] - 2026-10-03

### Added

- Opt-in online outdated reports for Nix inputs, Cargo, UV, npm, pnpm, modern Yarn, Composer and GitHub Actions, with
  explicit release entries and JSON command adapters. Live reports stay outside cached flake checks and preserve
  consumer manifests and lockfiles.
- Dependency inventories use native package-manager reports and upstream npm/Yarn libraries, including ecosystem version
  semantics and alias/workspace source handling.
- File-backed outdated providers use their package managers; explicit release entries use nvchecker's JSON report.
  Standalone tools require explicit source metadata, with no package catalogue or installed-environment inventory.
  Custom tools support runtime version discovery, reusable checker metadata and static skips.
- `lib.packagesFor toolPkgs` exposes the locally packaged debputy derivation for explicit release entries without
  copying its version string.
- A Python 3.14 project and UV lockfile, with uv2nix runtime/test environments, Ty checks and a Tyro-based outdated CLI.

### Changed

- Pinned nix-gritql v0.6.0, which uses the published Grit CLI artifact by default on supported platforms.

## [0.6.0] - 2026-10-01

### Added

- Salt/Jinja linting via `lint.salt` and explicit EditorConfig whitespace formatting/checking, with isolated policy
  resolution and formatter cache invalidation.

- A tracked-source coverage audit app with exact formatter/file-checker selection, declared project-test scopes,
  reasoned exceptions, whitespace classification, and Git-flake source omission reporting.

- Opt-in PHP formatting and linting through Mago, including `.inc` files, native configuration overrides, and a
  documented syntax/semantic sanity-check mode.

- Opt-in Debian metadata formatting and project linting through pinned debputy, with native configuration overrides,
  scoped diagnostics and writes, hermetic dependencies, and integration tests.

### Fixed

- CI now caches Nix build results in GitHub Actions and permits result substitution in normal and drift checks. The
  upstream-Nix compatibility job caches dependencies while still executing its checks. Check commands reject implicit
  lock-file updates.

- Search-root validation now distinguishes missing optional directories from filesystem errors. Inaccessible parents,
  symlink loops, and non-directory roots fail lint and coverage instead of silently skipping discovery.

- Unreadable directories and other fd traversal diagnostics now fail checker, coverage, and Debian discovery even when
  fd returns zero, instead of silently accepting a partial file list.

- Preserved literal commas and brace alternatives in lint includes, deduplicated overlapping matches, and failed
  discovery before checking partial results when a later glob is invalid.

- Fixed single custom search roots and normalized discovered paths in the coverage report.

- Rejected native whitespace exclusion flags that could match temporary filenames and silently skip source files;
  tool-level `exclude` options continue to select repository paths.

- Whitespace lint rejects fixing flags that could hide violations by repairing only a temporary copy. Whitespace
  policies require a Nix path or derivation output so mutable runtime paths cannot bypass formatter cache invalidation.

- Checker discovery errors now fail both batch and per-file runs; partial discovery output is never processed.

- File checkers disconnect stdin by default, with explicit `stdin = "inherit"` opt-in. Slash-containing lint include
  globs now fail at evaluation with basename-glob guidance.

- Matched the Biome schema to the working tool pin and excluded the Grit apply runner's cache from its golden
  comparison.

- Made the Grit terminal-color regression test portable across Linux and macOS by using nixpkgs' platform-specific
  `script` executable and command syntax.

## [0.5.0] - 2026-09-08

### Added

- Opt-in `format.grit` support for native `*.grit` patterns, using the pinned GritQL executable and failure-safe
  replacement.
- Markdown-only Grit pattern collections with colocated explanations, executable patterns, and regression samples.
- Read-only Grit pattern-test checks and apps for every profile, including ungated codemod collections.
- A read-only `grit-check` app that tests every Grit profile, scans every gated profile, attributes each output line,
  collapses passing operations, replays nonblank failure output once, retains terminal colors while respecting
  `NO_COLOR`, and reports one aggregate interactive result without realizing the individual failing check derivations.

### Fixed

- Included gated Grit and ast-grep scans, plus Grit pattern tests, in the normal `lint` and `validate` apps without
  invoking any apply runner or duplicating exported flake checks.
- Scoped Grit traversal to concrete target directories and applied composed exclusions through one rooted explicit
  ignore file, without consulting ambient ignore state or enumerating the repository root.
- Deduplicated files selected through overlapping Grit target roots and classified target-selection errors as runner
  failures.
- Kept the Grit formatter's fixed safe operation out of generic argument overrides.
- Replaced generated store-path headings in composed lint and validation output with stable labels.

## [0.4.0] - 2026-09-07

### Added

- Opt-in, named `lint.ast-grep` profiles with read-only checks, explicit codemod apps, root-relative configuration,
  composed exclusions, independently gated profiles, and package overrides.
- Opt-in, named `lint.grit` profiles backed by nix-gritql, with read-only structural checks, explicit codemod apps,
  composed exclusions, independently gated profiles, and package overrides.

### Changed

- Removed the repository-only golden fixture generator from the root flake's public outputs.

## [0.3.0] - 2026-09-03

### Added

- Opt-in XML and GPX formatting and well-formedness checking through `xmllint`, with deterministic indentation and
  failure-safe in-place writes.

## [0.2.0] - 2026-08-24

### Added

- `lint.extraProjectCheckers` for one-shot checks without trigger files.
- Shared `check.prepare` and `check.runtimeInputs` for hermetic check state.
- Opt-in protobuf, SQL and PO checkers, actionlint `configFile`, and Biome import organization.
- Direct pinned-tool access through `lib.toolPkgsFor system`.
- Required custom-formatter `cacheInputs`, made cache-visible with the real command and argv while retaining Nix
  dependency context.

### Fixed

- Built-in checker batch defaults are inherited unless explicitly overridden.
- `repochk` now discovers the shared project root when invoked from a subdirectory.

### Changed

- Unsupported systems, including `x86_64-darwin`, are rejected at the public boundary.

## [0.1.1] - 2026-08-23

### Fixed

- **Every tool that accepts a config path now takes one.** rustfmt, svgo and buf were missing theirs, so
  `format.svg.configFile` threw on a tool that has had `--config` all along.
- **A config is staged into the store under its own basename.** ruff picks its parser from that name, so a
  `pyproject.toml` arrived as `<hash>-pyproject.toml`, was read as a flat `ruff.toml`, and died on `[project]`.
- **`configure` returns `toolPkgs`.** A spliced checker had no supported way to reach the tool this library pins, which
  is the drift such a checker usually exists to catch.
- **A spliced formatter or checker is destructured strictly, like every toggle.** treefmt accepts an unknown key without
  complaint, so a misspelled `exclude` was dropped and the tool ran over files it was meant to leave alone.
- **A wrapped formatter reads its tool and argv at run time, terminated by `--`.** Passed beside the file list, `po`,
  `svg` and `caddyfile` read `--config` as a file to format. Baked into the wrapper, both were invisible to treefmt's
  cache key — two wrappers differing only in an embedded store path are the same size with the same mtime, so neither a
  config edit nor an svgo bump reformatted anything.

## [0.1.0] - 2026-08-23

- Initial release. `repofmt` over 21 languages, `repochk` over 8 linters, behind one `lib.configure`. See the README.
