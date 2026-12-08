{ toolPkgs }:
let
  python = toolPkgs.python3.withPackages (p: [
    p.editorconfig
    p.rich
  ]);
in
toolPkgs.writeShellApplication {
  name = "editorconfig-policy";
  text = ''
    exec ${python}/bin/python -E -s ${./whitespace.py} "$@"
  '';
}
