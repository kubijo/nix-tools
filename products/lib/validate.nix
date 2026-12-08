# Unlike the formatter and checker, PATH is left alone: the steps are a repo's own cargo
# and pytest, which want the dev shell they were started from.
{ lib, toolPkgsFor }:
{
  system,
  toolPkgs ? toolPkgsFor system,
  name ? "validate",
  formatter ? null,
  checker ? null,
  runtimeInputs ? [ ],
  failFast ? false,
  # Shell commands, or `{ name, run }` to label one in the output.
  steps ? [ ],
}:
let
  labelled = step: if lib.isString step then { run = step; } else step;

  all =
    lib.optional (formatter != null) {
      name = "Formatting";
      run = "${lib.getExe formatter} --ci";
    }
    ++ lib.optional (checker != null) {
      name = "Linting";
      run = lib.getExe checker;
    }
    ++ steps;

  # The steps take the formatter's own runtime, so `pnpm` and `prettier` share one node.
  inherited = lib.optional (formatter.passthru.nodejs or null != null) formatter.passthru.nodejs;
  source = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./validate.py
      ./terminal_env.py
    ];
  };
  settings = toolPkgs.writeText "validate.json" (
    builtins.toJSON {
      inherit failFast;
      bash = lib.getExe toolPkgs.bash;
      steps = map (
        step:
        let
          value = labelled step;
        in
        {
          inherit (value) run;
          name = value.name or value.run;
        }
      ) all;
    }
  );

in
toolPkgs.writeShellApplication {
  inherit name;
  runtimeInputs = inherited ++ runtimeInputs;
  text = ''
    exec ${import ./runtime-python.nix toolPkgs}/bin/python -E -s ${source}/validate.py ${settings} "$0" "$@"
  '';
}
