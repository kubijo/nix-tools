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
      throw "format.ignoreFile: `${path}` must end in a supported ignore filename";
  # treefmt compiles every include as a glob, even for an individual file.
  literal = lib.escape (lib.stringToCharacters "\\*?[]{},");
  relativePath = path: lib.removePrefix "./" (lib.path.subpath.normalise path);
  validPaths =
    paths:
    lib.isList paths
    && lib.all (path: lib.path.subpath.isValid path && !(lib.hasSuffix "/" path)) paths;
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
  patterns ? [ ],
  exclude ? [ ],
  priority ? 0,
  package ? toolPkgs.callPackage ../packages/omegasort.nix { },
  exe ? lib.getExe' package "omegasort",
}:
lib.optionalAttrs enable (
  assert lib.assertMsg (validPaths files)
    "format.ignoreFile.files requires a list of repository-relative file paths";
  assert lib.assertMsg (validPaths patterns)
    "format.ignoreFile.patterns requires a list of repository-relative globs";
  assert lib.assertMsg (
    files != [ ] || patterns != [ ]
  ) "format.ignoreFile requires at least one entry in files or patterns";
  let
    group = paths: lib.groupBy formatFor (lib.unique (map relativePath paths));
    fileGroups = group files;
    patternGroups = group patterns;
  in
  lib.mapAttrs' (
    format: _:
    lib.nameValuePair "ignoreFile-${format}" (
      {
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
        includes = map literal (fileGroups.${format} or [ ]);
        excludes = toTreefmtExcludes exclude;
        inherit priority;
      }
      // lib.optionalAttrs (patternGroups ? ${format}) { patterns = patternGroups.${format}; }
    )
  ) (fileGroups // patternGroups)
)
