{
  lib,
  toolPkgsFor,
  generatedFiles ? [ ],
  src ? null,
}:
let
  inherit (builtins) toJSON;
  options = import ./options.nix { inherit lib; };
  inherit (options)
    toggle
    fileCheckerOptions
    linkCheckerOptions
    checkerSpecOptions
    projectCheckerSpecOptions
    debianCheckerOptions
    defaultExcludeFiles
    defaultExcludeDirs
    ;
in
{
  system,
  toolPkgs ? toolPkgsFor system,
  emacs ? null,
  jdk ? null,
  elisp ? false,
  commonLisp ? false,
  scheme ? false,
  racket ? false,

  name ? "repochk",
  treeRootFile ? "flake.nix",
  exclude ? [ ],
  unexclude ? [ ],
  excludeDefaults ? true,
  # Under the tree, not $HOME — the `nix flake check` sandbox leaves $HOME unset.
  cacheDir ? ".tmp",
  extraRuntimeInputs ? [ ],
  # A repo's own checker, spliced into this enumeration so it inherits
  # the excludes and the quiet-on-success reporting instead of restating them.
  extraCheckers ? { },
  # Whole-project checks run exactly once and receive no synthetic file arguments.
  extraProjectCheckers ? { },

  nix ? true,
  shell ? true,
  yaml ? true,
  workflows ? true,

  # Language-specific, so off by default like their formatters.
  python ? false,
  kotlin ? false,
  robocop ? false,
  deptry ? false,
  basedpyright ? false,
  phpstan ? false,
  php ? false,
  debian ? false,
  whitespace ? false,
  salt ? false,
  javascript ? false,
  typescript ? false,
  # Cross-references rot silently as files move, but a repo has to opt into the reading.
  links ? false,
  protobuf ? false,
  sql ? false,
  po ? false,
  xml ? false,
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
  args =
    lib.mapAttrs (_: toggle fileCheckerOptions) {
      inherit
        nix
        shell
        yaml
        workflows
        python
        robocop
        php
        whitespace
        salt
        javascript
        typescript
        protobuf
        sql
        po
        xml
        ;
    }
    // {
      # `ignoreLinks` matches a link target rather
      # than a file, so this takes its own schema.
      links = toggle linkCheckerOptions links;
    }
    //
      lib.mapAttrs (name: import ./djlint-options.nix { inherit lib; } "lint.${name}" fileCheckerOptions)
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

  spliced = lib.mapAttrs (name: spec: { inherit name; } // checkerSpecOptions spec) extraCheckers;

  projectCheckers = lib.attrValues (
    lib.mapAttrs (name: spec: { inherit name; } // projectCheckerSpecOptions spec) projectSpecs
  );

  debianOptions = toggle debianCheckerOptions debian;
  configFlagged = import ./config-path.nix { inherit toolPkgs; };
  projectSpecs =
    lib.optionalAttrs debianOptions.enable {
      debian = {
        command =
          if debianOptions.exe != null then
            debianOptions.exe
          else
            lib.getExe' (
              if debianOptions.package != null then
                debianOptions.package
              else
                toolPkgs.callPackage ../packages/debputy.nix { }
            ) "debputy-nix-tools";
        options = [
          "lint"
          "--linter-exit-code"
        ]
        ++ configFlagged "--config" (
          if debianOptions.configFile != null then debianOptions.configFile else ../conf/debputy.yaml
        )
        ++ debianOptions.extraOptions;
        inherit (debianOptions) exclude;
      };
    }
    // (import ./deptry.nix { inherit lib toolPkgs; } deptry)
    // (import ./basedpyright.nix { inherit lib toolPkgs; } basedpyright)
    // (import ./phpstan.nix { inherit lib toolPkgs; } phpstan)
    // extraProjectCheckers;

  fileCheckers = lib.attrValues (
    import ./checkers.nix {
      inherit
        lib
        toolPkgs
        args
        src
        ;
    }
    // (import ./kotlin.nix {
      inherit
        lib
        toolPkgs
        jdk
        generatedFiles
        ;
    } "lint" kotlin)
    // (import ./lisp.nix { inherit lib toolPkgs emacs; } "lint" {
      inherit
        elisp
        commonLisp
        scheme
        racket
        ;
    })
    // spliced
  );
  nameCollisions = lib.intersectLists (map (checker: checker.name) fileCheckers) (
    lib.attrNames projectSpecs
  );

  # fd matches `--exclude` against any path component, so no `**/` form is needed.
  excludes =
    lib.optionals excludeDefaults (
      lib.subtractLists unexclude (defaultExcludeFiles ++ defaultExcludeDirs)
    )
    ++ exclude;

  fdArguments = import ./file-selection.nix { inherit lib; };
  fdArgs = checker: fdArguments excludes checker;

  source = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./checker.py
      ./terminal_env.py
    ];
  };
  settings = toolPkgs.writeText "checker.json" (toJSON {
    inherit
      name
      treeRootFile
      cacheDir
      excludes
      ;
    fd = lib.getExe toolPkgs.fd;
    files = map (
      checker:
      assert lib.assertMsg (lib.elem checker.stdin [
        "null"
        "inherit"
      ]) "${checker.name}: stdin must be null or inherit";
      {
        inherit (checker)
          name
          command
          options
          searchPaths
          batch
          stdin
          ;
        discoveryArgs = if checker.includes == [ ] then [ ] else fdArgs checker;
      }
    ) fileCheckers;
    projects = map (checker: {
      inherit (checker)
        name
        command
        options
        excludes
        ;
    }) projectCheckers;
  });

in
assert lib.assertMsg (
  nameCollisions == [ ]
) "a checker name cannot be both file-scoped and project-scoped: ${toString nameCollisions}";
toolPkgs.writeShellApplication {
  inherit name;

  passthru.outdatedEntries = lib.mapAttrsToList (
    name: spec:
    (import ./tool-records.nix { inherit lib toolPkgs emacs; }).metadata "lint.${name}" spec.outdated
  ) (lib.filterAttrs (_: spec: (spec.outdated or null) != null) (extraCheckers // projectSpecs));

  passthru.selection = {
    inherit excludes fileCheckers projectCheckers;
    files = map (checker: checker // { discoveryArgs = fdArgs checker; }) fileCheckers;
  };

  runtimeInputs = [
    toolPkgs.fd
    # PATH is nulled, so even `mkdir` has to be declared.
    toolPkgs.coreutils
    # actionlint silently skips `run:` blocks when it cannot find shellcheck.
    toolPkgs.shellcheck
  ]
  ++ extraRuntimeInputs;

  runtimeEnv.PATH = null;
  excludeShellChecks = [ "SC2123" ];

  text = ''
    exec ${import ./runtime-python.nix toolPkgs}/bin/python -E -s ${source}/checker.py ${settings} "$@"
  '';
}
