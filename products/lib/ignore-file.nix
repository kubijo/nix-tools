{
  lib,
  system,
  toolPkgs,
}:
let
  inherit (builtins) baseNameOf;
  formatFor =
    path:
    let
      name = baseNameOf path;
    in
    if
      lib.elem name [
        ".gitignore"
        ".ignore"
        ".rgignore"
        ".fdignore"
        ".prettierignore"
      ]
    then
      "git"
    else if name == ".containerignore" || lib.hasSuffix ".dockerignore" name then
      "docker"
    else if name == ".npmignore" then
      "npm"
    else
      throw "format.ignoreFile.files: unsupported ignore filename in `${path}`";
  # treefmt compiles every include as a glob, even for an individual file.
  literal = lib.escape (lib.stringToCharacters "\\*?[]{},");
  relativePath = path: lib.removePrefix "./" (lib.path.subpath.normalise path);
  inherit (import ./options.nix { inherit lib; }) toTreefmtExcludes;
  rewriteOnDiff = import ./rewrite-on-diff.nix { toolPkgsFor = _: toolPkgs; };
  renderer = rewriteOnDiff {
    inherit system;
    name = "ignore-file-render";
    render = src: out: ''"$tool" "''${args[@]}" -- ${src} > ${out}'';
  };
in
{
  enable ? true,
  files ? [ ],
  exclude ? [ ],
  priority ? 0,
  package ? toolPkgs.callPackage ../packages/omegasort.nix { },
  exe ? lib.getExe' package "omegasort",
}:
lib.optionalAttrs enable (
  assert lib.assertMsg (
    lib.isList files
    && files != [ ]
    && lib.all (path: lib.path.subpath.isValid path && !(lib.hasSuffix "/" path)) files
  ) "format.ignoreFile.files requires a nonempty list of repository-relative file paths";
  lib.mapAttrs' (
    format: paths:
    lib.nameValuePair "ignoreFile-${format}" {
      # Keep both the renderer and its inputs in treefmt's argv cache key.
      command = lib.getExe' toolPkgs.coreutils "env";
      options = [
        (lib.getExe renderer)
      ]
      ++ (
        if format == "git" then
          [
            exe
            "--sort"
            "gitignore"
            "--stdout"
          ]
        else
          [
            (lib.getExe' toolPkgs.python3 "python3")
            "-I"
            "${./ignore_file.py}"
          ]
      )
      ++ [ "--" ];
      includes = map literal paths;
      excludes = toTreefmtExcludes exclude;
      inherit priority;
    }
  ) (lib.groupBy formatFor (lib.unique (map relativePath files)))
)
