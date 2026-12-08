# Outdated reports

`configure { outdated = true; ... }` adds `apps.outdated` and `packages.repo-outdated`. Nix inputs are enabled by
default; other inventories need explicit opt-in:

```nix
outdated = {
  uv = true;
  githubActions = true;
  cargo.root = "service";
  yarn.root = "frontend";
};
```

```sh
nix run .#outdated
nix run .#outdated -- --json
nix run .#outdated -- --root /path/to/project --no-color
```

The command finds `treeRootFile` upward. It runs online, outside cached `checks` and `validate`.

In this repository, `just dev outdated` also compares supported tool packages against their upstream releases using the
explicit inventory in `maintenance/outdated.nix`. Versions come from the pinned packages, including tools not enabled on
this repository's files. Consumer flakes retain their own inventory configuration; this catalogue is not added
automatically.

## Results and failure behavior

| Exit | Meaning                                                                                |
| ---- | -------------------------------------------------------------------------------------- |
| 0    | All requested inventories resolved; no outdated findings                               |
| 1    | Outdated findings, without incomplete lookups                                          |
| 2    | Error, unknown, blocked, missing input or empty report; takes precedence over findings |

`--json` emits `schemaVersion = 2`, `state`, `counts`, and rows with `provider`, `project`, `name`, `source`, `state`,
`current`, `compatible`, `latest`, `detail`. States: `up-to-date`, `outdated`, `ahead`, `pinned`, `skipped`, `unknown`,
`blocked`, `error`. Unknown sources never count as current. Skips and pins stay visible without failing the report.
Relative `path:` Nix inputs are skipped because there is no upstream version to compare; they do not make the report
fail, even when the path points outside the declaring flake.

`latest` means upstream availability; `compatible` is a candidate, not a tested upgrade.

Schema 2 adds `project`: the configured name, `default` for legacy package-manager roots, or `""` for other providers.
Dependency names and project-relative `source` values are unchanged; use `(provider, project, name, source)` to identify
rows across projects. JSON consumers must accept schema 2. Custom adapters still return schema 1.

Rich detects terminal capabilities. Terminal output has compact bordered tables and public release/ref links;
interactive terminals also show live progress. Pipes get terse plain text. `TTY_COMPATIBLE=0` requests plain output, and
`TTY_INTERACTIVE=0` disables progress. `NO_COLOR=1` or `--no-color` disables ANSI, including when `FORCE_COLOR` is set.
Rich treats any nonempty `FORCE_COLOR` value as a request for terminal output; use `TTY_COMPATIBLE=0` to disable it.
JSON always retains full values without styling. Terse output puts the verdict last. Results keep configured order even
when jobs finish out of order.

## Configuration

Options: the providers below, `releases`, `adapters`, `skips`, `timeout` (45 seconds), `concurrency` (6, maximum 32),
and `githubApi` (default `https://api.github.com`; custom bases support commit lookups only). An attrset enables its
entry unless `enable = false`. Providers accept repository-relative `root` (default `.`); missing enabled inputs fail.
Native providers accept `package` or `exe`, which must satisfy the bundled client's CLI/JSON contract. Keep credentials
in the runtime environment or native client configuration.

Nix, Cargo, UV, npm, pnpm, Yarn and Composer also accept named projects:

```nix
outdated = {
  uv.projects = {
    tooling.root = ".";
    api.root = "src/api";
  };
  pnpm.projects = {
    probe.root = "tools/web-probe";
    app.root = "src/web/app";
  };
  nix.projects = {
    default.root = ".";
    qa.root = "qa";
  };
};
```

`projects` must be nonempty and cannot be combined with provider-level `root`. Each project requires `root`, relative to
the repository; absolute paths, parent traversal and escapes are rejected. Names use 1–64 letters, digits, `_` or `-`,
starting with a letter or digit. Package-manager tool overrides and Nix `lockFile` remain provider-level, so every Nix
project uses the same lock filename within its own root. Without `projects`, package-manager configuration checks one
`default` project, and Nix rows keep an empty `project`.

Each project uses its own manifests, locks and registry configuration in an isolated copy, with runtime credentials
inherited. Roots resolving to the same directory fail all aliases; distinct nested roots are allowed. A failed project
keeps other projects' results and forces exit 2. All jobs share `concurrency`; no project results are cached. Terminal
tables and plain-text rows identify projects as `provider/project`.

For pnpm, put `${…}` credentials in a user auth file selected with `NPM_CONFIG_USERCONFIG`; pnpm ignores them in
repository `.npmrc` files. See [pnpm authentication settings](https://pnpm.io/npmrc).

| Provider        | Default | Source and limit                                                     |
| --------------- | ------- | -------------------------------------------------------------------- |
| `nix`           | On      | `flake.lock`; relative paths skipped, other local need adapters.     |
| `cargo`         | Off     | `Cargo.toml`/`Cargo.lock`; Git sources need policy.                  |
| `uv`            | Off     | `pyproject.toml`/`uv.lock`; Git/URL/path sources need policy.        |
| `npm`           | Off     | `package-lock.json`; no compatibility claim.                         |
| `pnpm`          | Off     | `pnpm-lock.yaml`; `wanted` is the compatible candidate.              |
| `yarn`          | Off     | Modern `yarn.lock`; Classic rejected, unsupported locators visible.  |
| `composer`      | Off     | `composer.lock`; scripts/plugins disabled, platform policy honored.  |
| `emacs`         | Off     | Named Eask, Eldev, or `package.el` environments; installed metadata. |
| `githubActions` | Off     | Workflow refs; local skipped, dynamic refs unknown.                  |

Nix reads the runtime lock, including uncommitted changes; `--override-input` does not rewrite it. UV omits
`latest_version` for both current packages and failed lookups, so those rows stay `unknown` (exit 2).

Native reports use disposable copies, omitting `.git`, installed environments, build outputs and caches. External or
cyclic source symlinks fail. Use a self-contained workspace root. Ordinary manager writes land in the copy; native
metadata caches may change. Eask and Eldev also execute project code; see the trust requirements below.

GitHub uses runtime `GH_TOKEN` or `GITHUB_TOKEN`; exhausted API quota reports its reset time. Raw failed-command stderr
is withheld.

## Emacs packages

Supply a top-level `emacs` runtime and explicitly name the environments to inspect:

```nix
emacs = pkgs.emacs-nox;
outdated.emacs.projects = {
  plugin = { root = "plugin"; manager = "eask"; };
  library = { root = "library"; manager = "eldev"; };
  editor = {
    root = "editor";
    manager = "packageEl";
    packageDir = "/home/me/.emacs.d/elpa";
    archives = {
      gnu = "https://elpa.gnu.org/packages/";
      melpa = "https://melpa.org/packages/";
    };
    archivePriorities.gnu = 100;
    pins.example = "gnu";
  };
};
```

All three managers allow `archives`, `archivePriorities`, and `pins` overrides. Each supplied map replaces the manager's
corresponding map; omission inherits project configuration. Higher archive priority wins, then the newest version within
that priority; a package pin restricts lookup to its named archive. No archive/channel is hardcoded. `packageEl`
requires a package directory and nonempty archives; it does not evaluate your `init.el`.

Eask and Eldev read project manifests with their pinned native tools, then inspect installed descriptors for the
selected Emacs version. Set per-project `package` or `exe` to override the manager. `packageDir` can override its
installed-package directory too. Relative package directories must stay within the project; absolute directories are
explicit read-only inputs. Only package descriptors are copied; installed package code and autoloads are not loaded.
Eldev user and local configuration and Eask startup files are disabled.

Enable Eask and Eldev only for trusted projects. Their manifests execute with the invoking user's filesystem and network
permissions and inherit the process environment, including any CI credentials. Disposable copies redirect ordinary
relative writes, and the Emacs guard blocks specific package-management commands. These mechanisms do not sandbox
arbitrary manifest code.

Declared minimum versions are not installed baselines: missing installations remain `unknown`. Built-in dependencies and
local sources are visible skips, fixed Git revisions are pinned where the manager identifies them, and unsupported Git
sources remain unknown. Unknown/failed lookups retain exit 2. Archive indexes are fetched afresh; a failed refresh
cannot fall back to a cached current result. Emacs compares archive versions, including prerelease syntax; comparisons
across MELPA timestamp and release-version channels remain unknown. No compatibility candidate is claimed. Empty
environments produce a visible skip.

For packages supplied by Nix, use an explicit release entry. It compares archive metadata without executing Eask or
Eldev manifests:

```nix
outdated.releases.dash = {
  package = pkgs.emacsPackages.dash; # or version/versionCommand in archive version syntax
  provider = "elpa";
  project = "dash";
  archive = "https://elpa.gnu.org/packages/";
};
```

GNU ELPA, NonGNU ELPA, MELPA, MELPA Stable, and private ELPA-compatible archives use the same interface. Existing
Git/GitHub release entries and custom adapters remain available for other source policies. An unrelated release entry
does not hide an unknown discovered dependency. Keep credentials in runtime configuration rather than Nix strings.

## Release entries

A release name replaces matching inline tool metadata.

```nix
outdated.releases = {
  application = {
    package = myApplication; # or version = "1.2.3";
    repo = "owner/application";
  };
  "lint.custom" = {
    version = "2.0.0";
    repo = "owner/custom-checker";
    tags = true;
    tagPattern = "release-(?P<version>[0-9]+[.][0-9]+[.][0-9]+)";
  };
  extraPythonTool = {
    provider = "pypi";
    project = "extra-tool";
    version = "1.0";
  };
  externalGitTool = {
    provider = "git";
    url = "https://example.org/tool.git";
    version = "1.0";
  };
  debputy = {
    package = (nix-tools.lib.packagesFor pkgs).debputy;
    provider = "git";
    url = "https://salsa.debian.org/debian/debputy.git";
    tagPattern = ''(?:archive/)?debian/(?P<version>[0-9]+(?:\.[0-9]+)+)'';
  };
};
```

Pass an overridden Debian package explicitly in the debputy release entry.

GitHub uses releases by default; `tags = true` selects tags. Nix version refs use tags. `tagPattern` needs a named
`version` group. Unreadable versions become `skipped`; lookup failures remain errors. See
[nvchecker's selection rules](https://nvchecker.readthedocs.io/en/latest/usage.html).

Release entries for `pypi`, `npm`, and `crates` use public registries, independently of project `.npmrc` or UV indexes.
Native dependency providers still honor those settings.

`versionCommand` replaces `version`. Its output must be one version or match an entire `versionPattern` with named
`version` group. It runs in a disposable copy, with disconnected stdin and the configured timeout.

```nix
lint.extraCheckers.css = {
  command = myCssCheck;
  includes = [ "*.css" ];
  outdated = { package = pkgs.biome; provider = "npm"; project = "@biomejs/biome"; };
};
lint.extraProjectCheckers.templates = {
  command = myTemplateCheck;
  outdated.skip = "Versioned with this repository";
};
```

Inline metadata uses release-entry fields; no source is inferred. It does not affect the tool or formatter cache.
Releases, adapters, and skips need distinct names. For a standalone static skip:
`outdated.skips."lint.local" = "Versioned with this repository";`.

## Command adapters

Keep domain policy in the consumer:

```nix
outdated.adapters.application = {
  package = myOutdatedAdapter; # or exe = lib.getExe myOutdatedAdapter;
  args = [ "--policy" "application" ];
  runtimeInputs = [ pkgs.git ];
  root = ".";
  timeout = 60;
};
```

Adapters replace matching inline entries. An unrelated release entry does not clear an unknown native-source row. The
runner calls `exe args... --root <disposable-copy>` there, with stdin disconnected. Adapters exit **0** on valid
reports, even when outdated, and emit one JSON document:

```json
{
  "schemaVersion": 1,
  "results": [
    {
      "name": "application",
      "state": "outdated",
      "current": "1.0",
      "latest": "2.0",
      "detail": "Stable channel"
    }
  ]
}
```

Rows allow string `name`, `state`, `current`, `compatible`, `latest`, `detail`; `name` and `state` are required. Unknown
fields or states, empty/malformed output, timeout, and nonzero exit fail.

Test the working checkout without changing the consumer pin:

```sh
nix run --override-input nix-tools path:/path/to/nix-tools --no-write-lock-file .#outdated -- --json
```

Inspect exit 2; compare source coverage with the prior report and run consumer checks.
