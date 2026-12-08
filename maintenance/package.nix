{ toolPkgs, python }:
toolPkgs.writeShellScriptBin "nix-tools-maint" ''
  checkout=$1
  shift
  exec ${python}/bin/python -E -s "$checkout/maintenance/cli.py" --root "$checkout" "$@"
''
