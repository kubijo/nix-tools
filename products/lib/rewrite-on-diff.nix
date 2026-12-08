# Only a real diff reaches the file, preserving permissions and idempotent mtimes.
{ toolPkgsFor }:
{
  system,
  toolPkgs ? toolPkgsFor system,
  name,
  runtimeInputs ? [ ],
  allowEmpty ? false,
  render,
}:
let
  inherit (toolPkgs) lib;
  source = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./rewrite_on_diff.py
      ./terminal_env.py
    ];
  };
  # The public callback generates a shell command. Only argument binding lives here.
  renderer = toolPkgs.writeShellScript "${name}-render" ''
    set -euo pipefail
    source=$1 destination=$2 tool=$3
    shift 3
    args=("$@")
    ${render "\"$source\"" "\"$destination\""}
  '';
in
toolPkgs.writeShellApplication {
  inherit name runtimeInputs;
  # The tool and options remain runtime arguments so treefmt's cache keys see them.
  text = ''
    exec ${import ./runtime-python.nix toolPkgs}/bin/python -E -s ${source}/rewrite_on_diff.py ${renderer} ${lib.boolToString allowEmpty} "$@"
  '';
}
