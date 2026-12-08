{
  api,
  lib,
  toolPkgs,
  system,
  python,
}:
let
  source = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../products/lib
      ./emacs_test.py
      ./lisp_test.py
    ];
  };
  profiles = [
    "elisp"
    "commonLisp"
    "scheme"
    "racket"
  ];
  # Semantic lint rules are tested separately.
  # This shared policy checks that files formatted by each dialect
  # pass the corresponding whitespace checker.
  policy = toolPkgs.writeText "sift.yaml" "checkers: [trailing-whitespace]\nseverity: warning\ncomment-align: true\n";
  alternateStyle = toolPkgs.writeText "sift.yaml" "style: dangling\ncheckers: [trailing-whitespace]\n";
  project =
    changes:
    api.configure (
      lib.recursiveUpdate {
        inherit system toolPkgs;
        emacs = toolPkgs.emacs-nox;
        src = ./fixtures/outdated;
        treeRootFile = ".fixture-root";
        exclude = [ ".fixture-root" ];
        format =
          (lib.genAttrs [
            "nix"
            "shell"
            "markdown"
            "toml"
            "yaml"
            "json"
            "justfile"
          ] (_: false))
          // lib.genAttrs profiles (_: {
            configFile = policy;
          });
        lint =
          (lib.genAttrs [ "nix" "shell" "yaml" "workflows" ] (_: false))
          // lib.genAttrs profiles (_: {
            configFile = policy;
          });
      } changes
    );
  programs =
    changes:
    let
      p = project changes;
    in
    {
      format = lib.getExe p.formatter;
      lint = p.apps.lint.program;
      sift = lib.getExe (api.packagesFor toolPkgs).sift-lisp;
    };
  localOverrides = {
    format.elisp.exe = ./fixtures/lisp/tool-wrapper;
    lint.elisp.exe = ./fixtures/lisp/tool-wrapper;
  };
  variants = toolPkgs.writeText "lisp-programs.json" (
    builtins.toJSON {
      base = programs { };
      alternateStyle = programs { format.scheme.configFile = alternateStyle; };
      queries = programs { format.onUnmatched = "warn"; };
      native = programs {
        format.elisp = {
          backend = "elisp-autofmt";
          configFile = ../products/conf/elisp.el;
        };
        lint.elisp.native.byteCompile = true;
      };
      metadata = programs { lint.elisp.native.packageLint = true; };
      allNative = programs {
        lint.elisp.native = {
          byteCompile = true;
          checkdoc = true;
          packageLint = true;
        };
      };
      local = programs localOverrides;
      inherited = programs (lib.recursiveUpdate localOverrides { lint.elisp.stdin = "inherit"; });
    }
  );
  emacs = toolPkgs.emacs-nox;
  managerSettings = import ../products/lib/outdated-emacs.nix { inherit lib toolPkgs emacs; } {
    projects = {
      eask = {
        root = "eask";
        manager = "eask";
      };
      eldev = {
        root = "eldev";
        manager = "eldev";
      };
      local = {
        root = ".";
        manager = "eask";
        exe = ./fixtures/lisp/tool-wrapper;
      };
    };
  };
  clients = toolPkgs.writeText "emacs-clients.json" (
    builtins.toJSON (lib.mapAttrs (_: project: project.config) managerSettings.projects)
  );
  rejectsExtraOptions =
    phase: extraOptions:
    let
      p = project { ${phase}.elisp = { inherit extraOptions; }; };
      selected = if phase == "format" then p.formatter.selection else p.apps.lint.program;
    in
    !(builtins.tryEval (builtins.deepSeq selected true)).success;
in
assert builtins.hasContext (
  builtins.toJSON (lib.head (project localOverrides).formatter.selection.formatters.elisp.options)
);
assert lib.all
  (
    extraOptions:
    lib.all (phase: rejectsExtraOptions phase extraOptions) [
      "format"
      "lint"
    ]
  )
  [
    [
      "--comment-align"
      "outside.el"
    ]
    [ "--comment-align" ]
    [
      "--indent-char"
      "tab"
    ]
    [ "--fix" ]
    [ "--fi" ]
    [ "outside.el" ]
  ];
assert
  !(builtins.tryEval (
    builtins.deepSeq
      (project {
        emacs = null;
        lint.elisp.native.byteCompile = true;
      }).apps.lint.program
      true
  )).success;
assert
  !(builtins.tryEval (
    builtins.deepSeq
      (project {
        format.elisp.backend = "unknown";
      }).formatter.selection
      true
  )).success;
assert
  !(builtins.tryEval (
    builtins.deepSeq
      (project {
        format.scheme.options = [ "--force" ];
      }).formatter.selection
      true
  )).success;
assert
  !(builtins.tryEval (
    builtins.deepSeq
      (project {
        format.scheme.configFile = "sift.yaml";
      }).formatter.selection
      true
  )).success;
assert
  !(builtins.tryEval (
    builtins.deepSeq
      (project {
        outdated.emacs.projects.user = {
          root = ".";
          manager = "packageEl";
        };
      }).apps.outdated.program
      true
  )).success;
assert
  (import ../products/lib/tool-records.nix { inherit lib toolPkgs emacs; }).metadata "example" {
    provider = "elpa";
    project = "example";
    archive = "https://elpa.gnu.org/packages/";
    version = "1.0";
  } != { };
{
  lisp = toolPkgs.runCommandLocal "lisp" { } ''
    ${python}/bin/python ${source}/tests/lisp_test.py ${variants} -v
    touch "$out"
  '';
  outdated-emacs = toolPkgs.runCommandLocal "outdated-emacs" { } ''
    export NIX_TOOLS_EMACS_CLIENTS=${clients}
    ${python}/bin/python ${source}/tests/emacs_test.py ${lib.getExe emacs} ${source}/products/lib -v
    touch "$out"
  '';
}
