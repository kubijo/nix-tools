{
  lib,
  nix-gritql,
  toolPkgsFor,
  generatedFiles ? [ ],
}:
let
  inherit (builtins)
    baseNameOf
    getContext
    length
    toJSON
    ;
  options = import ./options.nix { inherit lib; };
  inherit (options)
    toggle
    formatterOptions
    gritFormatterOptions
    biomeFormatterOptions
    formatterSpecOptions
    defaultExcludes
    toTreefmtExcludes
    ;
in
{
  system,
  toolPkgs ? toolPkgsFor system,
  src ? null,
  # No default: a node tool takes the runtime
  # this repo already has, or none at all.
  nodejs ? null,
  jdk ? null,
  emacs ? null,
  elisp ? false,
  commonLisp ? false,
  scheme ? false,
  racket ? false,

  name ? "repofmt",
  # On treefmt 2.5, `error` logs and still exits 0, even under `--fail-on-change`.
  onUnmatched ? "fatal",
  walk ? "auto",
  treeRootFile ? "flake.nix",
  exclude ? [ ],
  unexclude ? [ ],
  excludeDefaults ? true,
  # PATH is nulled, so whatever a custom `command` shells out to belongs here.
  extraRuntimeInputs ? [ ],
  # Keyed by name: colliding with a built-in overrides it rather than adding a second.
  extraFormatters ? { },

  nix ? true,
  shell ? true,
  markdown ? true,
  toml ? true,
  yaml ? true,
  json ? true,
  justfile ? true,

  # Off by default: `onUnmatched = "fatal"` then reports the first unclaimed `.rs`,
  # instead of formatting it with a toolchain the repo never chose.
  rust ? false,
  cpp ? false,
  csharp ? false,
  kotlin ? false,
  properties ? false,
  robocop ? false,
  python ? false,
  php ? false,
  debian ? false,
  whitespace ? false,
  javascript ? false,
  typescript ? false,
  css ? false,
  html ? false,
  graphql ? false,
  scss ? false,
  protobuf ? false,
  sql ? false,
  po ? false,
  grit ? false,
  ignoreFile ? false,
  xml ? false,
  svg ? false,
  png ? false,
  caddyfile ? false,
  angular ? false,
  askama ? false,
  django ? false,
  golang ? false,
  handlebars ? false,
  jinja ? false,
  liquid ? false,
  nunjucks ? false,
  tera ? false,
}:
let
  # treefmt does not hash a command's store path, only its size and mtime.
  # Keep this wrapper constant and put the real command plus every declared input in `options`.
  customFormatter = toolPkgs.writeShellScript "custom-formatter" ''
    tool=$1
    option_count=$2
    shift 2

    tool_options=()
    while [ "$option_count" -gt 0 ]; do
      tool_options+=("$1")
      shift
      option_count=$((option_count - 1))
    done

    cache_count=$1
    shift
    while [ "$cache_count" -gt 0 ]; do
      shift
      cache_count=$((cache_count - 1))
    done

    exec "$tool" "''${tool_options[@]}" "$@"
  '';

  resolveCustom =
    spec:
    let
      resolved = formatterSpecOptions spec;
      contextual =
        label: input:
        let
          # Interpolation copies source paths and retains the context that `toString` drops.
          value = "${input}";
        in
        assert lib.assertMsg (
          getContext value != { }
        ) "extra formatter: ${label} must be a Nix path or derivation output";
        value;
      command = contextual "`command`" resolved.command;
      toolOptions = map (option: if lib.isString option then option else "${option}") resolved.options;
    in
    removeAttrs resolved [ "cacheInputs" ]
    // {
      command = customFormatter;
      options = [
        command
        (toString (length toolOptions))
      ]
      ++ toolOptions
      ++ [ (toString (length resolved.cacheInputs)) ]
      ++ map (contextual "`cacheInputs` entries") resolved.cacheInputs;
    };

  args =
    lib.mapAttrs (_: toggle formatterOptions) {
      inherit
        nix
        shell
        markdown
        toml
        yaml
        json
        justfile
        rust
        cpp
        csharp
        properties
        python
        php
        whitespace
        debian
        css
        html
        graphql
        scss
        protobuf
        sql
        po
        xml
        svg
        png
        caddyfile
        ;
    }
    // {
      grit = toggle gritFormatterOptions grit;
    }
    // lib.mapAttrs (_: toggle biomeFormatterOptions) {
      inherit javascript typescript;
    }
    //
      lib.mapAttrs (name: import ./djlint-options.nix { inherit lib; } "format.${name}" formatterOptions)
        {
          inherit
            angular
            askama
            django
            golang
            handlebars
            jinja
            liquid
            nunjucks
            tera
            ;
        };

  ignoreFormatters = toggle (import ./ignore-file.nix { inherit lib system toolPkgs; }) ignoreFile;

  configuredFormatters =
    import ./formatters.nix {
      inherit
        lib
        system
        toolPkgs
        nodejs
        nix-gritql
        args
        ;
    }
    // (import ./lisp.nix { inherit lib toolPkgs emacs; } "format" {
      inherit
        elisp
        commonLisp
        scheme
        racket
        ;
    })
    // ignoreFormatters
    // (toggle ((import ./robocop.nix { inherit lib toolPkgs src; }).formatter resolveCustom) robocop)
    // (import ./kotlin.nix { inherit lib toolPkgs jdk; } "format" kotlin)
    // lib.mapAttrs (_: resolveCustom) extraFormatters;

  selectGitignore = lib.filter (p: baseNameOf p == ".gitignore");
  gitignorePaths = selectGitignore (ignoreFormatters.ignoreFile-git.includes or [ ]);
  gitignorePatterns = selectGitignore (ignoreFormatters.ignoreFile-git.patterns or [ ]);
  splitGitignoreDefault =
    excludeDefaults
    && !(lib.elem ".gitignore" unexclude)
    && (gitignorePaths ++ gitignorePatterns != [ ]);
  gitignoreGlobs = options.anywhere ".gitignore";
  # treefmt's global exclusions win over includes.
  # Keep the .gitignore default on other formatters
  # when this one selects files or patterns.
  formatters = lib.mapAttrs (
    name: spec:
    if splitGitignoreDefault && name != "ignoreFile-git" then
      spec // { excludes = (spec.excludes or [ ]) ++ gitignoreGlobs; }
    else
      spec
  ) configuredFormatters;
  formatterUnexclude = unexclude ++ lib.optional splitGitignoreDefault ".gitignore";
  clangFormatters = lib.filter (name: args.${name}.enable && !(extraFormatters ? ${name})) [
    "cpp"
    "csharp"
  ];
  formatterDefaults =
    defaultExcludes
    ++ lib.optionals (clangFormatters != [ ]) [
      ".clang-format"
      "_clang-format"
      ".clang-format-ignore"
    ];
  excludes =
    toTreefmtExcludes (
      lib.optionals excludeDefaults (lib.subtractLists formatterUnexclude formatterDefaults) ++ exclude
    )
    ++ map (lib.escape (lib.stringToCharacters "\\*?[]{},")) generatedFiles;

  buildProjectConfig =
    clangFormatters: settings:
    if
      clangFormatters != [ ] || lib.any (spec: spec ? patterns) (lib.attrValues settings.formatter)
    then
      assert lib.assertMsg (src != null) "resolving project formatter inputs requires a project source";
      toolPkgs.runCommandLocal "treefmt.toml"
        {
          config = toolPkgs.writeText "formatter-settings.json" (toJSON settings);
          inherit src;
        }
        ''
          ${lib.getExe' toolPkgs.python3 "python3"} ${./ignore_file_patterns.py} "$src" "$config" ${lib.escapeShellArgs clangFormatters} > resolved.json
          ${lib.getExe' toolPkgs.remarshal "json2toml"} resolved.json "$out"
        ''
    else
      toolPkgs.treefmt.buildConfig settings;

  buildConfig = buildProjectConfig [ ];
  treefmtConfig = buildProjectConfig (lib.optionals (src != null) clangFormatters) {
    on-unmatched = onUnmatched;
    inherit excludes;
    # Unlisted .gitignore files still pass under on-unmatched=fatal. This
    # no-op belongs only to treefmt; it provides no formatter coverage.
    formatter =
      lib.optionalAttrs splitGitignoreDefault {
        ignoreFile-unselectedGit = {
          command = lib.getExe' toolPkgs.coreutils "true";
          includes = gitignoreGlobs;
          excludes = lib.optionals (ignoreFormatters.ignoreFile-git.excludes == [ ]) gitignorePaths;
        };
      }
      // formatters;
  };
in
assert lib.assertMsg (lib.elem onUnmatched [
  "fatal"
  "error"
  "warn"
  "info"
  "debug"
]) "onUnmatched: expected one of fatal|error|warn|info|debug, got ${onUnmatched}";
lib.warnIf (onUnmatched == "error")
  "onUnmatched = \"error\" logs and still exits 0 on treefmt 2.5 — use \"fatal\" to gate"
  (
    toolPkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [
        toolPkgs.gitMinimal
        # `buf format` shells out to `diff`, which PATH being nulled would otherwise hide.
        toolPkgs.diffutils
      ]
      ++ extraRuntimeInputs;
      runtimeEnv.PATH = null;
      excludeShellChecks = [ "SC2123" ];
      # Carried forward so a dev shell or validate step reuses it instead of adding a second.
      passthru = {
        inherit nodejs buildConfig;
        outdatedEntries = lib.mapAttrsToList (
          name: spec:
          (import ./tool-records.nix { inherit lib toolPkgs emacs; }).metadata "format.${name}" spec.outdated
        ) (lib.filterAttrs (_: spec: (spec.outdated or null) != null) extraFormatters);
        selection = { inherit formatters excludes; };
      };
      # Searches upward for the marker, so a subdirectory and a sandbox copy both work.
      # Without it, `--walk auto` outside a git repo roots at the config file: /nix/store.
      text = ''
        exec ${lib.getExe toolPkgs.treefmt} \
          --config-file ${treefmtConfig} \
          --tree-root-file ${treeRootFile} \
          --walk ${walk} \
          "$@"
      '';
    }
  )
