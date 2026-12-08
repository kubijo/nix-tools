# An mdformat plugin registering one codeformatter per fence tag,
# so a fenced block is formatted by the very tool that formats
# a file of that language.
{
  lib,
  toolPkgs,
  # tag -> argv, each reading the block on stdin and writing it to stdout.
  commands,
}:
let
  inherit (builtins) toJSON;
  tags = lib.attrNames commands;

  pyproject = toolPkgs.writeText "pyproject.toml" ''
    [build-system]
    requires = ["setuptools"]
    build-backend = "setuptools.build_meta"

    [project]
    name = "mdformat-fences"
    version = "0.1.0"

    [project.entry-points."mdformat.codeformatter"]
    ${lib.concatMapStringsSep "\n" (tag: ''"${tag}" = "mdformat_fences:format_${tag}"'') tags}

    [tool.setuptools]
    packages = ["mdformat_fences"]

    [tool.setuptools.package-data]
    mdformat_fences = ["fence_commands.json"]
  '';

  commandsFile = toolPkgs.writeText "fence_commands.json" (toJSON commands);

in
toolPkgs.python3Packages.buildPythonPackage {
  pname = "mdformat-fences";
  version = "0.1.0";
  pyproject = true;
  build-system = [ toolPkgs.python3Packages.setuptools ];
  doCheck = false;
  src = toolPkgs.runCommandLocal "mdformat-fences-src" { } ''
    mkdir -p "$out/mdformat_fences"
    cp ${pyproject} "$out/pyproject.toml"
    cp ${./mdformat_fences.py} "$out/mdformat_fences/__init__.py"
    cp ${commandsFile} "$out/mdformat_fences/fence_commands.json"
  '';
}
