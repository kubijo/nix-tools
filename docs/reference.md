# Configuration reference

[Quick start](../README.md)

- [Formatter tools](#repofmt) · [Lint tools](#repochk)
- [Options](#options) · [Custom tools](#splicing-in-your-own-tools) · [Exported checks](#exported-checks)
- [PHP type checks](#php-type-checks) · [PHP and Debian](#php-and-debian-packaging) · [HTML templates](#html-templates)
  · [Salt and whitespace](#saltjinja-and-whitespace)
- [Coverage](#coverage-audit) · [Grit](#grit) · [ast-grep](#ast-grep) · [Pinning and cache](#pinning-and-cache)
- [Generated files](#generated-files)

## repofmt

| Toggle       | Tool                     | Globs                           | Default |
| ------------ | ------------------------ | ------------------------------- | ------- |
| `nix`        | [`nixfmt`]               | `*.nix`                         | ✅ on   |
| `shell`      | [`shfmt`]                | `*.sh` `*.bash` `*.envrc`       | ✅ on   |
| `markdown`   | [`mdformat`]             | `*.md` `*.markdown`             | ✅ on   |
| `toml`       | [`taplo`]                | `*.toml`                        | ✅ on   |
| `yaml`       | [`yamlfmt`]              | `*.yaml` `*.yml`                | ✅ on   |
| `json`       | [`biome`]                | `*.json` `*.jsonc`              | ✅ on   |
| `justfile`   | [`just`]                 | `justfile` `*.just`             | ✅ on   |
| `rust`       | [`rustfmt`]              | `*.rs`                          | ❌ off  |
| `cpp`        | clang-format             | C/C++ sources and headers       | ❌ off  |
| `csharp`     | clang-format             | `*.cs`                          | ❌ off  |
| `kotlin`     | ktlint or ktfmt          | `*.kt` `*.kts`                  | ❌ off  |
| `properties` | built-in whitespace      | `*.properties`                  | ❌ off  |
| `robocop`    | Robocop                  | `*.robot` `*.resource`          | ❌ off  |
| `python`     | [`ruff`]                 | `*.py` `*.pyi`                  | ❌ off  |
| `elisp`      | [`Sift`]                 | `*.el`                          | ❌ off  |
| `commonLisp` | [`Sift`]                 | `*.lisp` `*.cl` `*.asd` `*.lsp` | ❌ off  |
| `scheme`     | [`Sift`]                 | `*.scm` `*.ss` `*.sld` `*.sps`  | ❌ off  |
| `racket`     | [`Sift`]                 | `*.rkt` `*.rktd` `*.rktl`       | ❌ off  |
| `php`        | [`Mago`]                 | `*.php` `*.inc`                 | ❌ off  |
| `debian`     | [`debputy`]              | supported Debian metadata¹      | ❌ off  |
| `ignoreFile` | [`omegasort`], built-in  | Git, Docker, npm ignore files   | ❌ off  |
| `whitespace` | [`editorconfig-checker`] | `*.sls` `*.j2` `*.jinja`        | ❌ off  |
| `javascript` | [`biome`]                | `*.js` `*.mjs` `*.cjs` `*.jsx`  | ❌ off  |
| `typescript` | [`biome`]                | `*.ts` `*.mts` `*.cts` `*.tsx`  | ❌ off  |
| `css`        | [`biome`]                | `*.css`                         | ❌ off  |
| `html`       | [`biome`]                | `*.html` `*.htm`                | ❌ off  |
| `graphql`    | [`biome`]                | `*.graphql` `*.gql`             | ❌ off  |
| `scss`       | [`prettier`]             | `*.scss` `*.sass`               | ❌ off  |
| `protobuf`   | [`buf`]                  | `*.proto`                       | ❌ off  |
| `sql`        | [`sqlfluff`]             | `*.sql`                         | ❌ off  |
| `po`         | [`msgcat`]               | `*.po` `*.pot`                  | ❌ off  |
| `grit`       | [`GritQL`]               | `*.grit`                        | ❌ off  |
| `xml`        | [`xmllint`]              | `*.xml` `*.gpx`                 | ❌ off  |
| `svg`        | [`svgo`]                 | `*.svg`                         | ❌ off  |
| `png`        | [`oxipng`]               | `*.png`                         | ❌ off  |
| `caddyfile`  | [`caddy`]                | `Caddyfile` `*.caddyfile`       | ❌ off  |

`javascript.organizeImports` and `typescript.organizeImports` opt into a Biome assist phase before formatting, using the
same pinned executable, config and scope. This mode rejects a wholesale `options` replacement.

Use `format.ignoreFile.patterns` to select ignore files in the project's `src`. The formatter and coverage audit use the
same exact paths. Matched pathnames must be UTF-8 so treefmt can read them from its TOML configuration. With a
Git-backed flake, add new files to Git to include them. This example selects the root `.gitignore` and every nested
`.gitignore`.

```nix
{
  format.ignoreFile.patterns = [ "**/.gitignore" ];
}
```

Within a pattern, `*`, `?`, and bracket expressions match within one path component. Braces are literal. A whole `**`
component matches zero or more directories. For example, `"packages/*/.npmignore"` selects direct children of
`packages`, and `"**/ref/**/.gitignore"` selects `.gitignore` files in or below any directory named `ref`. Patterns must
end in a supported basename or a Docker filename pattern such as `"**/*.Dockerfile.dockerignore"` so the formatter can
be chosen from the filename. Use `format.ignoreFile.files` for exact paths, including literal `[` or `*` characters. You
can combine both lists. Unselected `.gitignore` files retain their default exclusion. Other unselected ignore files
follow the usual `onUnmatched` policy.

| Format   | Filenames                                                                                       |
| -------- | ----------------------------------------------------------------------------------------------- |
| `git`    | `.gitignore`, `.ignore`, `.rgignore`, `.fdignore`, `.prettierignore`                            |
| `docker` | `.dockerignore`, `*.dockerignore` (such as `build.Dockerfile.dockerignore`), `.containerignore` |
| `npm`    | `.npmignore`                                                                                    |

Git files use omegasort's Git-aware mode, which sorts within groups and retains duplicate rules. When npm falls back to
`.gitignore`, its interpretation of exceptions can differ from Git's. Prettier also interprets a leading byte-order mark
on a negation differently.

Docker and npm files use a conservative sorter for adjacent plain exclusions such as `dist/`, `*.log`, and `tmp`. Lines
with whitespace, negations, comments, escapes, or more complex glob syntax stay in place, along with blank lines and
line endings. All inputs must be UTF-8. Successful changes preserve file permissions, and a clean run preserves
timestamps.

Use `format.exclude` for files every formatter should skip. Set `exclude` and `priority` on `format.ignoreFile` to apply
them to this formatter alone. Use `package` or `exe` to override the Git group's omegasort executable. For custom word,
IP, or network list formatters, use `(nix-tools.lib.packagesFor pkgs).omegasort`.

The Grit formatter uses the GritQL revision pinned through `nix-gritql`. Because `grit format` is directory-scoped,
repofmt formats its selected `*.grit` files in isolation and replaces the originals only after the complete batch
succeeds. Its operation is fixed, so `format.grit` deliberately does not accept `configFile`, `options`, or
`extraOptions`. Markdown pattern files remain ordinary Markdown inputs.

`onUnmatched` defaults to `fatal`, so the first unclaimed file type fails the run rather than rotting unformatted.

Disabled tools are not evaluated.

**A formatter that runs on a language runtime takes yours, or refuses to build.** `rust` needs `rust.exe` or
`rust.package`, because nixpkgs' rustfmt drags in a 1.6 GiB toolchain beside the one you already pin. `scss` and `svg`
need a top-level `nodejs`, which both are rebuilt against, so enabling either or both lands exactly one node closure:

```nix
nix-tools.lib.configure {
  inherit system src;
  nodejs = pkgs.nodejs_24; # one runtime for every node tool
  format = {
    rust.exe = lib.getExe' toolchain "rustfmt";
    scss = true;
    svg = true;
  };
}
```

`project.packages` already carries that runtime alongside the tools, so a dev shell built from it cannot end up on a
second node.

## repochk

| Toggle         | Tool                                           | Globs                                    | Default |
| -------------- | ---------------------------------------------- | ---------------------------------------- | ------- |
| `nix`          | [`statix`] + [`deadnix`]                       | `*.nix`                                  | ✅ on   |
| `shell`        | [`shellcheck`]                                 | `*.sh` `*.bash` `.envrc`                 | ✅ on   |
| `yaml`         | [`yamllint`]                                   | `*.yaml` `*.yml`                         | ✅ on   |
| `workflows`    | [`actionlint`]                                 | `.github/workflows` `.forgejo/workflows` | ✅ on   |
| `python`       | [`ruff check`][`ruff`]                         | `*.py` `*.pyi`                           | ❌ off  |
| `robocop`      | Robocop                                        | `*.robot` `*.resource`                   | ❌ off  |
| `kotlin`       | ktlint                                         | `*.kt` `*.kts`                           | ❌ off  |
| `deptry`       | [deptry](https://deptry.com/)                  | named Python projects                    | ❌ off  |
| `basedpyright` | [basedpyright](https://docs.basedpyright.com/) | configured Python projects               | ❌ off  |
| `php`          | [`Mago`]                                       | `*.php` `*.inc`                          | ❌ off  |
| `phpstan`      | [PHPStan](https://phpstan.org/)                | configured PHP projects                  | ❌ off  |
| `debian`       | [`debputy`]                                    | project-scoped Debian metadata¹          | ❌ off  |
| `salt`         | [`salt-lint`]                                  | `*.sls` `*.j2` `*.jinja`                 | ❌ off  |
| `whitespace`   | [`editorconfig-checker`]                       | `*.sls` `*.j2` `*.jinja`                 | ❌ off  |
| `javascript`   | [`biome lint`][`biome`]                        | `*.js` `*.mjs` `*.cjs` `*.jsx`           | ❌ off  |
| `typescript`   | [`biome lint`][`biome`]                        | `*.ts` `*.mts` `*.cts` `*.tsx`           | ❌ off  |
| `links`        | [`lychee`]                                     | `*.md` `*.markdown`                      | ❌ off  |
| `protobuf`     | [`buf lint`][`buf`]                            | `*.proto`                                | ❌ off  |
| `sql`          | [`sqlfluff lint`][`sqlfluff`]                  | `*.sql`                                  | ❌ off  |
| `po`           | [`msgfmt`]                                     | `*.po`                                   | ❌ off  |
| `xml`          | [`xmllint`]                                    | `*.xml` `*.gpx`                          | ❌ off  |

Tools with a formatter counterpart share its tool and config, so `ruff check` and `ruff format` cannot disagree about
line length. `sql` requires `configFile`, since SQLFluff cannot safely guess a dialect. `links` resolves on-disk targets
only — an unreachable host never fails it — and takes patterns matched against the link rather than the file holding it:

```nix
lint.links = {
  exclude = [ "CHANGELOG.md" ]; # files this checker skips
  ignoreLinks = [ "^https?://" "generated/.*" ]; # targets it will not resolve
};
```

An omitted `batch` inherits the built-in default; an explicit bool overrides it. Custom checkers still default to
`false`. File checkers receive `/dev/null` on stdin by default. Set `stdin = "inherit"` to deliberately read the
caller's input. Discovery completes before invocation, and any discovery failure fails the runner without processing
partial results, in both batch and per-file modes. Traversal diagnostics (including unreadable directories) are fatal
even when fd exits zero; the coverage audit and Debian discovery enforce the same rule. Explicitly excluded directories
remain outside discovery scope.

Lint `includes` are basename globs: use `"omv-protondrive"`, not `"usr/sbin/omv-protondrive"`. Slash-containing patterns
fail at evaluation with an actionable error. Custom checkers can use `searchPaths = [ "usr/sbin" ];` with basename
includes to narrow scope. Formatter includes retain treefmt's path-glob support. Each lint glob is passed unchanged to
fd, including literal commas and brace alternatives. Overlapping includes check each matching path once per search root.
Missing search directories are optional. Inaccessible parents, symlink loops, and non-directory search roots fail
discovery in both lint and coverage; they are not treated as missing directories.

Like repofmt, repochk searches upward for the top-level `treeRootFile` before scanning, so subdirectory runs cover the
same repository.

## C, C++, C# and Kotlin

Supply clang-format through `format.cpp.package` or `exe`. The built-in selects `*.c`, `*.cc`, `*.cpp`, `*.cxx`, `*.h`,
`*.hh`, `*.hpp` and `*.hxx`. Set `format.cpp.extraIncludes = [ "*.java" ];` to add Java while retaining those defaults.
`includes` replaces the default selection. The default style is LLVM. Supply a project's `.clang-format` through
`configFile` so its contents participate in the formatter cache, or pass an inline style in `extraOptions`. The
formatter cache includes the paths and contents of the project's `.clang-format-ignore` files. Re-evaluate the flake
after changing an ignore policy, including one in a subdirectory. With default exclusions enabled, whole-repository runs
skip the policy files themselves (`.clang-format`, `_clang-format` and `.clang-format-ignore`). Use `unexclude` to
select one with a custom formatter.

`format.csharp` selects `*.cs` and uses clang-format's built-in Microsoft style. It accepts the same overrides as
`format.cpp`. To preserve the earlier dev-branch style, set
`format.csharp.extraOptions = [ "--style={BasedOnStyle: Microsoft, NamespaceIndentation: All, ColumnLimit: 100}" ];`.

```nix
{
  format.cpp.package = pkgs.llvmPackages.clang-unwrapped;
  format.csharp.package = pkgs.llvmPackages.clang-unwrapped;
  jdk = pkgs.jdk25;
  format.kotlin.configFile = ./.editorconfig;
  lint.kotlin.configFile = ./.editorconfig;
}
```

Kotlin formatting and linting are independently enabled. Both select ordinary Kotlin and Gradle Kotlin scripts. The
default formatter and the file checker use pinned ktlint with the supplied JDK. A tool-specific `package` or `exe` takes
precedence and can supply its own runtime. The top-level `jdk` also joins `project.packages`.

ktlint reads the declared EditorConfig as a root policy, including sections scoped to paths within the repository.
Omitting `configFile` uses ktlint's own defaults. Both phases process the selected files in an isolated tree so the same
policy applies in a checkout and a sandbox. Formatting keeps the corrections ktlint made even when an unfixable
violation in the batch makes the command exit 1. The lint checker batches by default and reports paths relative to the
project root. Relative ktlint baseline, ruleset and reporter paths also resolve from the project root, so CI can collect
reports such as `--reporter=checkstyle,output=build/ktlint.xml`.

Projects using ktfmt and a project-scoped detekt check can select ktfmt explicitly.

```nix
{
  format.kotlin = {
    tool = "ktfmt";
    package = toolPkgs.ktfmt;
    extraOptions = [ "--kotlinlang-style" ];
  };
}
```

Keep detekt in `lint.extraProjectCheckers` with the project's source scope and policy. Enabling `lint.kotlin` selects
ktlint independently of the selected formatter.

## Java properties

Set `format.properties = true;` to format `*.properties`, including `gradle.properties`, without a JDK. Remove any
matching global or formatter exclusions when migrating. Coverage counts this as whitespace formatting.

If your project requires lint coverage and has no properties linter, move these files from any all-stage exception to a
lint-only entry in `coverage.exceptions`. This lets the audit check that formatting still covers them.

```nix
{
  includes = [ "*.properties" ];
  stages = [ "lint" ];
  reason = "Gradle parses these formatted files and the project has no properties linter";
}
```

The formatter normalizes CRLF and CR to LF and adds a missing final newline to nonempty files. A final unpaired
backslash keeps its original line ending because it can continue a property value. Spaces and tabs, including trailing
value spaces and continuation indentation, are preserved byte for byte. The formatter accepts ASCII-compatible text such
as UTF-8 and ISO-8859-1.

## Robot Framework

Supply a package containing the `robocop` executable to either phase. Both select `*.robot` suites and `*.resource`
files. Formatting runs `robocop format`. Linting batches the selected paths into `robocop check` and counts as semantic
lint in coverage. It disables automatic fixes and the `exit_zero` setting so violations fail lint and files stay intact.

```nix
{
  format.robocop = {
    package = developmentPython;
    configFile = ./pyproject.toml;
  };
  lint.robocop = {
    package = developmentPython;
    configFile = ./pyproject.toml;
  };
}
```

Both phases accept a Nix path inside `src` or a project-relative string for `configFile`. Robocop opens that file in the
checkout, so relative imports and `cache_dir` resolve from its directory. The formatter includes the declared config in
treefmt's cache key. List additional policy files such as imported rules in `format.robocop.cacheInputs`. Omitting
`configFile` keeps native config discovery. In that case, list discovered policies in `cacheInputs` too. Either phase
accepts `exe` for a specific executable. The formatter disables Robocop's own cache.

treefmt passes explicit paths to Robocop. To have Robocop apply its native exclusions to those paths, set
`force_exclude = true` under `[tool.robocop]`. This applies to editor buffers as well as on-disk formatting.

## Lisp tooling

`format.elisp`, `format.commonLisp`, `format.scheme`, and `format.racket` use pinned Sift, with matching `lint` options.
They inherit the usual `includes`, `exclude`, `package`, `exe`, and `configFile` settings. Each invocation sets its
dialect and passes an explicit configuration, so personal/system Sift configuration is not loaded. The default
configuration uses community formatting and warning-level linting. The package is also available as
`(nix-tools.lib.packagesFor pkgs).sift-lisp` (distinct from the unrelated search program called `sift`). Set
`configFile` to a Nix path or derivation output so configuration changes invalidate the formatter cache.

Scheme excludes directories named `queries`, which conventionally hold Tree-sitter queries. Exclude any additional
non-Scheme `.scm` files in your repository. Add `*.sls` explicitly when needed for Scheme; it otherwise overlaps Salt
files. Excluded query files still need their own formatter or a global exclusion when `onUnmatched = "fatal"`. Clojure
and Fennel are not supported by these profiles.

```nix
format = {
  elisp = true;
  commonLisp = true;
  scheme.configFile = ./sift.yaml;
  racket = true;
};
lint = {
  elisp = true;
  scheme.configFile = ./sift.yaml;
};
```

Configure Sift style and lint rules through `configFile`. Lisp profiles reject `options` and nonempty `extraOptions` so
command-line arguments cannot change file selection or enable mutation during linting.

Native Emacs tooling is optional and uses your runtime:

```nix
emacs = pkgs.emacs-nox; # top-level configure argument
format.elisp = {
  backend = "elisp-autofmt"; # default: "sift"
  # configFile = ./format-elisp.el; # explicit Lisp settings, instead of Sift YAML
  loadPath = [ "lisp" ];
};
lint.elisp = {
  native = {
    byteCompile = true;
    checkdoc = true;
    packageLint = true;
  };
  loadPath = [ "lisp" ];
};
```

Native checks are all disabled by default; enabling them adds them to Sift linting. Byte-compilation treats warnings as
failures and writes artifacts into a temporary directory. Native tooling does not load personal startup files or
file-local evaluation. `loadPath` contains existing project-relative directories. The native formatter bundles
`elisp-autofmt` for the supplied Emacs, defaults to spaces, width 80 and no quoted-data formatting, and rewrites only
changed files. Configure it through `configFile`.

## Python dependency checks

For a root-level `pyproject.toml`:

```nix
lint.deptry.projects.app = { };
```

For separate projects:

```nix
lint.deptry.projects = {
  api = { root = "services/api"; sourceRoots = [ "src" "scripts" ]; };
  worker = { root = "services/worker"; sourceRoots = [ "." "src" ]; };
};
```

Each project runs once in lint, validate and the linting flake check. Paths:

- `root`: working directory, relative to the repository root; default `"."`.
- `sourceRoots`: scan and import roots, relative to `root`; default `[ "." ]`.
- `configFile`: manifest, relative to `root`; default `"pyproject.toml"`. Nix paths use the store without changing
  `root`.

Roots must exist within their parent scope. Missing or invalid paths, manifests and tool errors fail the check.
Overlapping roots scan once but retain all import roots. Nested manifests do not stop a parent's scan.

[Native configuration](https://deptry.com/usage/) owns dependency groups, module mappings, namespaces, rules and
exclusions. Generic file exclusions do not apply; no generated-code exclusions are added. For CLI-only dependencies, use
`[tool.deptry.per_rule_ignores]`, e.g. `DEP002 = ["my-cli-package"]`.

Checks run offline without installing dependencies or using a developer's virtualenv. The isolated executable's package
metadata may be incomplete: `package_module_name_map` supplies import mappings; transitive checks need a pinned
`package`/`exe` containing the project's dependencies.

Other options: `enable`, project-level `package`, `exe` (takes precedence), `extraOptions` and `outdated`. The
`--config` and `--known-first-party` flags are reserved; use `configFile` and the manifest instead. Declare
[coverage](#coverage-audit) as `lint:deptry-<name>` and [releases](outdated.md#release-entries) via `outdated` or
`outdated.releases.deptry`.

## Python type checks

Provide a repository-relative config path and Nix Python environment:

```nix
lint.basedpyright.projects.api = {
  configFile = "services/api/pyproject.toml";
  python = pkgs.python314.withPackages (ps: [ ps.requests ]);
};
```

The file must contain a nonempty `[tool.basedpyright]` table controlling strictness, sources, exclusions and imports.
Its directory becomes the working directory. Each project runs once in lint, validate and the linting flake check,
without installing dependencies. Missing config or Python executables fail; generic file exclusions do not apply.

The tool is pinned; optional fields are `package`, `exe` (takes precedence), `outdated` and `reporter`. Declare coverage
as `lint:basedpyright-<name>`.

`reporter = "rich"` adds relative locations and terminal hyperlinks using the locked Python runtime. Rich detects
terminal capabilities; pipes get plain text. `TTY_COMPATIBLE=0` requests plain output from a terminal and `NO_COLOR=1`
disables styling even when `FORCE_COLOR` is set. The default is `"native"`.

## PHP type checks

Provide a Nix PHP environment and native configuration:

```nix
lint.phpstan.projects.client = {
  php = pkgs.php;
  configFile = "phpstan.neon";
};
```

Runs once per project in lint, validate and the linting flake check. `root` defaults to the repository root;
`configFile` must be a project-relative string. Both paths must exist inside their parent scope. Runs use the project
root as cwd. [Native configuration](https://phpstan.org/config-reference) owns targets, exclusions, strictness, PHP
version, baselines, bootstrap files, stubs and extensions. Generic file exclusions do not apply.

Pinned PHPStan uses the supplied PHP's extensions and ini, ignoring ambient `PHPRC` and `PHP_INI_SCAN_DIR`. Optional
fields: `package`, `exe` (wins), `extraOptions`, `outdated`. Complete CLI overrides may supply their own runtime; the
selected PHP is first on `PATH`. Relative executables resolve from the project root. For Composer overrides, add the
selected PHP to `check.runtimeInputs` and run `patchShebangs --build vendor/bin/phpstan` after copying dependencies.

`extraOptions` accepts `--level`/`-l`, `--error-format`, `--autoload-file`/`-a`, `--memory-limit`, and progress,
verbosity, ANSI, non-interactive, debug, Xdebug and `--fail-without-result-cache` switches. Configuration/target
replacements, abbreviated options, fixes, baseline generation and non-analysis modes are rejected.

Prepare dependencies before running apps; use `check.prepare` for sandboxed checks. No dependencies are installed:

```nix
exclude = [ "vendor/**" ]; # File tools skip dependencies; PHPStan can read their types.
check.prepare = "cp -r ${composerDeps}/vendor ./vendor";
```

[Larastan](https://github.com/larastan/larastan) consumers must also prepare Laravel bootstrap state. PHPDoc supports
local type analysis; HTTP response validation remains application code.

Declare coverage as `lint:phpstan-<name>`, `kind = "semantic"`. `outdated` uses the shared explicit release metadata.

## PHP and Debian packaging

```nix
format.php = true;
lint.php = {
  # Syntax and semantic sanity checks, without coding-style or complexity rules.
  extraOptions = [ "--semantics" ];
};
format.debian = true;
lint.debian = true;
```

PHP uses the pinned Mago executable for both formatting and linting. Plain `lint.php = true` runs Mago's normal rules;
`--semantics` selects its lightweight validation mode. Neither mode runs whole-program type analysis or needs PHP,
Composer, or application dependencies. `.inc` is included for consumers such as OpenMediaVault plugins. `format.php` and
`lint.php` accept the standard file-tool options, including `configFile`, `package`, `exe`, and `extraOptions`.
Formatting uses Mago's default style. Both commands explicitly receive `lib.conf.mago` unless overridden; a
project-local `mago.toml` is therefore used only when passed as `configFile`.

¹ Debian formatting covers `debian/control`, `debian/copyright` (DEP-5), `debian/tests/control`, and `debian/watch`
(deb822 version 5). It uses debputy's `black` style; override that through `extraOptions` or replace the formatter's
`options`. Legacy watch syntax is unsupported by this formatter. Maintainer scripts remain shell inputs. Files such as
`debian/rules`, `debian/changelog`, `debian/source/format`, `*.install`, and `*.triggers` need formatting exclusions
unless another formatter claims them.

Debian linting runs once from the repository root and checks debputy's supported files: control, changelog, copyright,
rules, tests/control, patches/series, upstream/metadata, watch, and debputy.manifest. Manifest checking is partial;
debputy reports when its separate `check-manifest` command would be needed. Packaging must live in the root `debian/`
directory. A repository with no selected packaging files is a no-op; selected files require `debian/control` as package
context. Excluded control files can still supply context, but their own diagnostics are suppressed.

`lint.debian` accepts `enable`, `exclude`, `configFile`, `package`, `exe`, and `extraOptions`. It has no `includes` or
`batch` option because it is a project checker. Global and phase exclusions compose with its exclusions, including
diagnostics attributed to related files. `extraProjectCheckers.debian` replaces the built-in project checker. Linting
reports severe issues through a failing exit status, never fixes files, and leaves spellchecking off by default.
Built-package checks such as Lintian belong after a consumer's package build.

The locally packaged debputy includes a `debputy-nix-tools` adapter that limits upstream's directory-wide operations to
the runner's scope. Package overrides must provide that executable; `exe` overrides must implement the same contract:
`reformat [options] -- files...`, `lint [options]`, or `coverage` (JSON array of selected lint paths), with an optional
`--config PATH`. Lint selection uses the composed `REPOCHK_EXCLUDES_JSON`; formatting accepts only the supported
root-relative paths. The upstream `debputy` executable alone does not implement this contract.

Both Debian toggles accept a native debputy YAML `configFile`, defaulting to `lib.conf.debputy`. The adapter isolates
user configuration and loads only that file. This config controls debputy's diagnostics settings; formatting style is
selected through the command options. Tool and configuration paths remain visible to treefmt's cache. Debian formatting
rejects malformed deb822 before rewriting files and preserves file modes.

## HTML templates

`format` and `lint` independently expose `nunjucks`, `jinja`, `django`, `handlebars`, `liquid`, `golang`, `angular`,
`tera` and `askama`, sharing the pinned [`djLint`] package and default policy. All are off by default. Enabled entries
require nonempty `includes` selecting **HTML** templates; there are no fallback globs.

```nix
let
  policy = {
    configFile = ./djlint.toml;
  };
in
{
  format.nunjucks = policy // {
    includes = [ "*.html.njk" ];
  };
  lint.nunjucks = policy // {
    includes = [ "*.html.njk" ];
  };
  format.jinja = policy // {
    includes = [ "*.html.j2" ];
  };
  lint.jinja = false;
}
```

Omitting `configFile` uses `lib.conf.djlint`: four-space indentation, 120-column lines and registration of Nunjucks'
`switch` block. Custom policies using that block should include `custom_blocks = ["switch"]`. Config accepts native
TOML, `[tool.djlint]` in `pyproject.toml`, or JSON `.djlintrc`, supplied as a Nix path or derivation output. Each entry
overrides the policy's profile. The adapter ignores ambient configs; runner-level file selection still applies. Tool,
adapter, profile, policy and style flags participate in the formatter cache key.

The Nunjucks profile always disables native set/function expression formatting: djLint's JSON/Python literal rewrites
can change Nunjucks string values. This also applies with a custom policy.

Standard options apply, except wholesale formatter `options` replacement. `extraOptions` accepts style/rule flags such
as `[ "--indent" "2" ]`; policy `per-file-ignores` regexes match repository-relative paths. Native selection, pragma,
mode, profile, external config/rule and `--warn` switches are rejected. Unsupported config keys fail explicitly.

djLint provides HTML/template style lint, not full template parsing or rendering. Keep rendering, escaping and
application validation in project checks. Salt, JSON and systemd templates should retain whitespace formatting and their
existing semantic checks. When adopting djLint, remove its patterns from overlapping formatters; keep any required
whitespace lint. `format.html` continues to use Biome.

## Salt/Jinja and whitespace

```nix
format.whitespace = { configFile = ./.editorconfig; };
lint.whitespace = { configFile = ./.editorconfig; };
lint.salt = true;

# Keep the consumer's strict rendering and output validation.
lint.extraProjectCheckers.templates = {
  command = "${pythonEnv}/bin/python";
  options = [ "scripts/check_templates.py" ];
};
```

`lint.salt` uses salt-lint's native rules for `*.sls`, `*.j2`, and `*.jinja`. The shipped `lib.conf.salt-lint` policy
exempts Jinja extensions from rule 205 (the `.sls` extension requirement); it retains that rule for Salt states.
`configFile` accepts a native salt-lint YAML policy, and `extraOptions` accepts native flags such as `[ "-x" "206" ]`.
An ambient `.salt-lint` is ignored. Both batch and per-file execution disconnect stdin unless explicitly opted in.

`format.whitespace` is **whitespace formatting**, using editorconfig-checker's `--fix`. It normalizes trailing
whitespace, line endings and final newlines according to the supplied policy. It does not reindent templates, format
HTML, or change Jinja control blocks. `lint.whitespace` checks the same policy, including any additional EditorConfig
rules the native checker supports. Neither validates Salt semantics, rendered YAML/JSON, or systemd units. Keep those
checks, OMV schemas and runtime tests in the consumer.

For these two toggles, `configFile` is an **EditorConfig file**, not editorconfig-checker's JSON configuration. Supply a
Nix path such as `./.editorconfig` or a derivation output. Plain runtime path strings are rejected so policy changes
cannot bypass the formatter cache. The default `lib.conf.editorconfig` specifies UTF-8, LF, a final newline and no
trailing whitespace, without indentation or line-length rules. A supplied policy applies its sections to
repository-relative paths. Ambient parent and nested `.editorconfig` files are ignored; put overrides in sections of the
explicit policy. The adapter resolves each file's properties and runs the native checker on an isolated copy. A
successful fix updates bytes only when changed and preserves file permissions. Native checks that `--fix` cannot repair
still fail. `package`/`exe` replace the native editorconfig-checker executable; `extraOptions` passes native options
except `--config` (use `configFile`) and `--exclude`/`-exclude` (use the tool's `exclude` option). Native exclusion
flags would match temporary filenames rather than repository paths and are rejected, including `=value` forms. Check
mode also rejects `--fix`/`-fix`, including their `=value` forms; use `format.whitespace` for fixes. Tool, adapter and
policy paths participate in the formatter cache key.

Defaults select only the three template extensions. Use `includes` to add plain configuration and unsupported Debian
text files, keeping native debputy and shell formatting for the files they own. For example:

```nix
format.whitespace = {
  configFile = ./.editorconfig;
  includes = [ "*.sls" "*.j2" "*.jinja" "*.conf" "debian/*" "debian/source/format" ];
  exclude = [ "debian/control" "debian/copyright" "debian/tests/control" "debian/watch"
    "debian/*.postinst" "debian/*.postrm" "debian/*.preinst" "debian/*.prerm" ];
};
# Lint patterns use basenames. includes = [ "*" ] can retain a previous whole-project
# whitespace check; exclusions must preserve the same consumer policy.
lint.whitespace = {
  configFile = ./.editorconfig;
  includes = [ "*" ];
  exclude = [ "LICENSE" ];
};
```

To replace a custom whitespace formatter and whole-project whitespace checker without reducing their scope, copy all
existing includes/excludes into these options, account for the shared default exclusions, and compare coverage. Use
top-level `unexclude = [ ".editorconfig" ];` if the policy file itself should be checked and formatted, then include
`.editorconfig` in the formatter. Explicitly unexclude generated metadata only if the old whitespace check covered it.
Remove the custom salt-lint stdin wrapper after enabling `lint.salt`; keep basename lint patterns. Retain existing
`php -l`, strict template rendering and project tests alongside Mago and debputy.

## Generated files

Declare a generator once to exclude its outputs from formatting, check their freshness during lint, and publish a
regeneration app. For example, a consumer can generate Kotlin from a Rust definition with typeshare.

```nix
{
  generated.wire = {
    command = lib.getExe (
      pkgs.writeShellApplication {
        name = "make-wire";
        runtimeInputs = [ pkgs.typeshare ];
        text = ''
          typeshare "$NIX_TOOLS_SOURCE_ROOT/src/kotlin/wire.rs" \
            --lang=kotlin --java-package=gallery.wire --output-file=kotlin/src/Wire.kt
        '';
      }
    );
    files = [ "kotlin/src/Wire.kt" ];
  };
}
```

`command` is an executable Nix path or packaged executable. Optional `options` supply additional arguments. The runner
starts the command in an empty temporary directory with parent directories for all declared outputs. Read current
checkout inputs from `$NIX_TOOLS_SOURCE_ROOT` and write outputs relative to the working directory. Each output must be a
regular file with a unique, literal path relative to the project root.

`nix run .#lint` and the `linting` flake check compare all declared files byte for byte and show a diff for stale or
missing output. `nix run .#generate-wire` installs changed files after successful generation and preserves timestamps
for matching files. Other files produced in the temporary directory are discarded. The app also accepts `--check`.

The coverage audit associates each output with its freshness check and a formatting exception. By default, `lint.kotlin`
skips the exact generated paths. Set `lint.kotlin.includeGenerated = true;` to run ktlint on them as well. Other file
linters and project checks use their configured selections.

## Coverage audit

`nix run .#coverage` maps **tracked files** to the resolved formatters, file linters and declared project checks.
`--json` emits the complete versioned report; `--check` fails on uncovered required stages, missing source files,
untracked files or project checks with undeclared scope. This app audits selection and runs no formatter, linter or
project test. It does not replace `validate` or `flake check` and is not automatically added to either gate.

Git submodules (index mode `160000`) are omitted from per-file rows because their content belongs to another repository.
They require no coverage exception and produce neither `missing-file` nor `flake-source` gaps, even when absent or
represented by an empty directory in `src`. Deleted tracked regular files still report `missing-file`.

```nix
coverage = {
  required = [ "format" "lint" ]; # optionally add "tests"
  checkerKinds.php-syntax = "syntax"; # classify an existing custom file checker
  projectChecks = {
    "lint:templates" = {
      includes = [ "*.sls" "*.j2" "*.jinja" ];
      kind = "semantic";
      description = "Strict rendering followed by YAML/JSON/systemd validation";
    };
    "validate:tests" = {
      includes = [ "*.py" "usr/sbin/omv-protondrive" ];
      kind = "test";
      description = "Consumer unit and runtime tests";
    };
  };
  exceptions = [
    { includes = [ "LICENSE" ]; reason = "Verbatim upstream license text"; }
    { includes = [ "*.lock" ]; reason = "Generated dependency locks validated by the package manager"; }
    { includes = [ "README.md" ]; stages = [ "lint" "tests" ]; reason = "Prose; Markdown formatting suffices"; }
  ];
};
```

Project scope is explicitly **declared**, not inferred from arbitrary commands. Keys reference configured
`lint.extraProjectCheckers` as `lint:<name>`, structural lint step names as `lint:<step name>`, or named
`validate.steps` as `validate:<name>`. Built-in debputy selection comes directly from its diagnostic registry. Custom
file checkers have kind `unspecified` until classified through `checkerKinds`. Kinds are `semantic`, `syntax`,
`whitespace`, `test`, and `unspecified`. Built-in generated-file checks use `freshness`. Semantic, syntax and freshness
checks satisfy the lint stage, and only `test` satisfies the tests stage. Whitespace formatting satisfies the formatting
stage while remaining clearly labeled; whitespace lint never satisfies semantic/syntax lint coverage.

Declaration and exception scopes use Git glob pathspecs: basename patterns match at any depth; slash-containing patterns
match relative to the repository root. Both accept `exclude`. Exception reasons must be nonempty; exceptions explain
audit gaps without changing tool selection or weakening fatal unmatched-file handling. Default exclusions such as
generated lock files still appear and need an explicit reason when auditing them.

The report uses treefmt itself to record formatter selections, and the same fd arguments as repochk for lint selection.
It lists ignored outputs separately, identifies untracked files omitted by Git flakes, and compares paths with the
configured `src` snapshot (`in_flake_source`). Run the report from the Git checkout with `treeRootFile` at its root. A
`path:` source can include untracked files; this does not make them tracked or safe to omit from a later Git-based
invocation. The audit describes selection, not test execution or line coverage.

## Grit

Structural checks and their explicit codemod counterparts use named `lint.grit` profiles. `patterns` is an existing
directory containing only subdirectories and regular Markdown pattern files. Each filename stem is a stable Grit name,
must match `^[a-z][a-z0-9_]*$`, and must be unique across the collection. A document's first heading is its title, its
first paragraph is the violation explanation, its single `grit` fence is the executable pattern, and the following code
fences are executable samples: an input/output pair asserts a rewrite, while an unpaired input asserts no match.
Omitting `=>` makes a match-only policy; including it makes a fixable policy or codemod. The generated Grit
configuration remains an internal store artifact.

`paths` contains existing directories relative to the consumer source root. It bounds traversal; `exclude` contains
root-relative globs that are pruned during that traversal:

```nix
lint.grit = {
  profiles = {
    policy = {
      patterns = ./.config/grit/policy;
      paths = [ "crates" ];
    };
    rename-widget-api = {
      patterns = ./.config/grit/codemods/rename-widget-api;
      paths = [ "widgets" ];
      gate = false;
    };
  };
};
```

Every profile requires `patterns` and at least one target in `paths`, and exports `grit-NAME-check`, `grit-NAME-apply`,
and `grit-NAME-test` apps. Enabling Grit also exports the aggregate `grit-check` app. Profiles are gated by default and
add a `checks.grit-NAME` entry; `gate = false` keeps the repository scan out of `flake check`, `lint`, and `validate`.
Pattern tests are always read-only and therefore export a `checks.grit-NAME-test` entry and join the normal lint and
validation apps even for codemod-only profiles. Gated scans join those local gates through the same aggregate app.

Only an apply app rewrites files; apply apps never join formatting, linting, validation, or checks. Selection ignores
ambient Git and user ignore files, walks only the configured directories, deduplicates overlapping roots, and composes
repository-wide and lint exclusions with each profile's exclusions. Grit apps accept no runtime arguments, preserving
the profile's declared behavior and scope.

A top-level `package` replaces the Grit executable for every profile, while `toolPkgs` supplies its runner dependencies.
`gritArgs.common` accepts `--log-level`; `.check` and `.apply` additionally accept `--verbose`. Check output retains
Grit's file, location, match-or-rewrite kind, Markdown explanation, and pattern name.

Use `nix run .#grit-check` for interactive diagnostics. It discovers every profile, tests every pattern collection,
scans every gated profile even after an earlier failure, prefixes output with the profile and operation, and reports one
aggregate result without building the failing check derivations. Successful operations collapse to one line; a failure
replays that operation's complete nonblank output exactly once. On a terminal, attribution is dimmed, passes are green,
and Grit's diagnostic colors are retained. `NO_COLOR` suppresses all styling; redirected output remains plain unless the
caller explicitly forces color. Use the individual checks or `nix flake check` for CI, where independently cached
derivations are the intended interface. The aggregate exits `1` for policy or pattern-test failures and `2` when it
observes a runner or infrastructure failure.

## ast-grep

ast-grep uses the same named-profile model. `configFile` is relative to the consumer source root; paths referenced by
the config, including `ruleDirs`, remain relative to the config file itself:

```nix
lint.ast-grep = {
  profiles.policy = {
    configFile = ".config/ast-grep/sgconfig.yml";
    paths = [ "crates" "web app" ];
  };
};
```

The `policy` profile exports the read-only `checks.ast-grep-policy` check and the explicit `apps.ast-grep-policy-check`
and `apps.ast-grep-policy-apply` apps. The apps accept no runtime arguments: their configuration and scope come only
from the profile. Check mode forces findings to error severity; only the apply app supplies `--update-all`. Profiles are
gated by default; `gate = false` retains both apps without adding a check. Neither app joins the default `format` app.
Gated check apps join `lint` and `validate`; apply apps never join any gate. Exported checks stay separate, so
`flake check` scans each gated profile once. Repository-wide and lint exclusions compose with each profile's exclusions.
A top-level `package` replaces the shared ast-grep executable; otherwise the selected `toolPkgs.ast-grep` is used.

## Options

Every toggle is a bool or an attrset of that entry's options, and the attrset is destructured strictly, so a misspelled
key throws rather than being ignored. Excludes come in three narrowing layers:

Most formatter toggles accept `enable`, `exclude`, `includes`, `extraIncludes`, `configFile`, `package`, `exe`,
`options`, `extraOptions` and `priority`; the fixed-operation Grit formatter omits the three argument/configuration
fields. File checkers omit `options`, `extraIncludes` and `priority`, and add `batch` and `stdin`. `links` also takes
`ignoreLinks`. `grit` and `ast-grep` each take `package` plus a strict `profiles` attrset. Grit profiles contain
`patterns`, `paths`, `exclude`, `gritArgs`, and `gate`; ast-grep profiles contain `configFile`, `paths`, `exclude`, and
`gate`.

```nix
nix-tools.lib.configure {
  inherit system src;
  exclude = [ "vendor/**" ]; # every formatter, checker, and structural profile
  unexclude = [ "Cargo.toml" ]; # drop one of the defaults
  format = {
    exclude = [ "generated/**" ]; # the formatter alone
    yaml = {
      configFile = ./yamlfmt.yml; # replaces the shipped default
      exclude = [ "helm/**" ]; # this language alone
    };
  };
  lint.exclude = [ "fixtures/**" ]; # the checker and structural profiles
}
```

XML and GPX use the same opt-in scope in both runners:

```nix
format.xml = true;
lint.xml = true;
```

The checker verifies well-formed XML and namespace usage; it does not perform DTD, XML Schema or GPX schema validation.

`lib.conf` exposes the shipped configs and `lib.defaultExcludes` the default exclude list, so either can be extended
rather than restated.

`configFile` works for every tool that has one: taplo, yamlfmt, biome (`json`, `javascript`, `typescript`, `css`,
`html`, `graphql`), prettier, rustfmt, ruff, Mago, debputy, salt-lint, whitespace, djLint, SQLFluff, svgo, buf and
actionlint. nixfmt, shfmt, mdformat, just, msgcat, msgfmt, xmllint and oxipng take none, and say so at eval rather than
dropping the setting. `caddy fmt` is the odd one out: its `--config` names the file to format, not a style, so wiring it
would format the wrong file.

File-tool configs are staged into the store under their own basename, since ruff picks its parser from that and would
read a `<hash>-pyproject.toml` as a flat `ruff.toml`. One consequence the library cannot paper over: ruff resolves `src`
relative to the config's own directory, so a repo passing its own ruff config needs
`[tool.ruff.lint.isort] known-first-party = [...]` or first-party detection silently stops working.

## Splicing in your own tools

A repo's homegrown tooling joins the runners rather than running beside them, so it inherits the excludes, the single
pass and the reporting instead of restating all three:

```nix
format.extraFormatters.stylelint = {
  command = ./stylelint-wrapper; # joins treefmt's run, so it shares the cache
  includes = [ "*.scss" ];
  cacheInputs = [ ./stylelint.config.mjs ./pnpm-lock.yaml ];
  priority = 1; # after the scss formatter
};

lint.extraCheckers.ruff = {
  command = lib.getExe (nix-tools.lib.toolPkgsFor system).ruff;
  options = [ "check" ];
  includes = [ "*.py" ];
  batch = true; # one invocation for every match, not one per file
};
```

`cacheInputs` is required, even when empty. The library makes the custom command, its argv and these config/manifest
paths visible to treefmt's cache key without passing cache-only paths to the command.

Use `nix-tools.lib.toolPkgsFor system` while constructing splices, rather than a dummy `configure` call or the
consumer's unrelated nixpkgs.

Naming a built-in overrides it rather than adding a second. Anything whole-project rather than per-file belongs at the
project-checker layer and runs once without a trigger glob or synthetic file arguments:

```nix
lint.extraProjectCheckers.codegen = {
  command = ./check-generated-bindings;
  options = [ "--locked" ];
  exclude = [ "fixtures/**" ];
};
```

Project checks join repochk's aggregate report. Composed excludes are available as JSON in `REPOCHK_EXCLUDES_JSON` for
commands that traverse files themselves.

The returned values remain ordinary attrsets and lists, so unrelated checks and apps can still be added at the output
level:

```nix
checks.${system} = project.checks // { my-integration = pkgs.runCommandLocal "…" { } "…"; };
apps.${system} = project.apps // { serve = { type = "app"; program = "…"; }; };
devShells.${system}.default = pkgs.mkShellNoCC { packages = project.packages ++ [ pkgs.cargo-deny ]; };
```

And a command that only needs to run in the local gate is a `validate.steps` entry.

`validate` runs formatting, linting and every configured step, reporting the highest exit code. Set
`validate.failFast = true` to stop at the first failure. Validation steps inherit the caller's `PATH`; include their
dependencies in the consumer's dev shell.

## Exported checks

The formatting and linting checks copy `src` into a sandbox and run the complete local file-tool configuration.
`check.prepare` can materialize store-backed state such as dependency trees after each copy:

```nix
project = nix-tools.lib.configure {
  inherit system src;
  check.prepare = "cp -r ${frontendDeps}/node_modules frontend/node_modules";
  check.runtimeInputs = [ pkgs.coreutils ];
};
```

Structural profile checks run directly against immutable source inputs and do not inherit `check.prepare` or
`check.runtimeInputs`; their check derivations therefore behave like their explicit check apps.

There is no `localOnly` splice: if required state cannot be prepared hermetically, use the local apps or validate gate
and do not export `project.checks`.

## Pinning and cache

Keep `nixpkgs-pinned` independent of the consumer's nixpkgs: tool versions and shipped configs are tested together. Use
`toolPkgs` for a deliberate per-project override.

The default tool set also applies the temporary release overrides in `products/packages/tool-overrides.nix`. Each
override yields to nixpkgs when its packaged version catches up; explicit `toolPkgs` arguments remain untouched.

Consumers keep the versions recorded in their own `flake.lock` until they explicitly update the nix-tools input.
Updating nix-tools can change formatter output and lint rules; it does not require updating the consumer's own nixpkgs.

Formatter commands and declared configuration inputs must participate in treefmt's cache key. Built-in adapters handle
this; custom formatters declare additional inputs through `cacheInputs`. Hiding a mutable config inside a wrapper can
otherwise leave stale formatting results.

[`actionlint`]: https://rhysd.github.io/actionlint/
[`biome`]: https://biomejs.dev/
[`buf`]: https://buf.build
[`caddy`]: https://caddyserver.com
[`deadnix`]: https://github.com/astro/deadnix
[`debputy`]: https://salsa.debian.org/debian/debputy
[`djlint`]: https://djlint.com/
[`editorconfig-checker`]: https://github.com/editorconfig-checker/editorconfig-checker
[`gritql`]: https://github.com/biomejs/gritql
[`just`]: https://github.com/casey/just
[`lychee`]: https://github.com/lycheeverse/lychee
[`mago`]: https://mago.carthage.software/
[`mdformat`]: https://mdformat.rtfd.io/
[`msgcat`]: https://www.gnu.org/software/gettext/manual/html_node/msgcat-Invocation.html
[`msgfmt`]: https://www.gnu.org/software/gettext/manual/html_node/msgfmt-Invocation.html
[`nixfmt`]: https://github.com/NixOS/nixfmt
[`omegasort`]: https://github.com/houseabsolute/omegasort
[`oxipng`]: https://github.com/oxipng/oxipng
[`prettier`]: https://prettier.io/
[`ruff`]: https://github.com/astral-sh/ruff
[`rustfmt`]: https://github.com/rust-lang/rustfmt
[`salt-lint`]: https://github.com/warpnet/salt-lint
[`shellcheck`]: https://www.shellcheck.net/
[`shfmt`]: https://github.com/mvdan/sh
[`sift`]: https://github.com/jjba23/sift
[`sqlfluff`]: https://www.sqlfluff.com/
[`statix`]: https://github.com/molybdenumsoftware/statix
[`svgo`]: https://github.com/svg/svgo
[`taplo`]: https://taplo.tamasfe.dev
[`xmllint`]: https://gnome.pages.gitlab.gnome.org/libxml2/xmllint.html
[`yamlfmt`]: https://github.com/google/yamlfmt
[`yamllint`]: https://github.com/adrienverge/yamllint
