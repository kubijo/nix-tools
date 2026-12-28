{
  lib,
  toolPkgs,
  treeRootFile,
}:
entries:
let
  inherit (builtins)
    dirOf
    getContext
    length
    match
    toJSON
    ;
  entry =
    name:
    {
      command,
      files,
      options ? [ ],
    }:
    assert lib.assertMsg (
      match "[A-Za-z0-9][A-Za-z0-9._-]*" name != null
    ) "generated: invalid generator name `${name}`";
    assert lib.assertMsg (
      getContext "${command}" != { }
    ) "generated.${name}.command must be a Nix path or packaged executable";
    assert lib.assertMsg
      (
        lib.isList files
        && files != [ ]
        && lib.all (
          file:
          lib.isString file
          && lib.all (
            part:
            !(lib.elem (lib.toLower part) [
              ""
              "."
              ".."
              ".git"
            ])
          ) (lib.splitString "/" file)
        ) files
      )
      "generated.${name}.files requires nonempty, root-relative file paths without ., .. or .git components";
    let
      settings = toolPkgs.writeText "generate-${name}.json" (toJSON {
        inherit name files treeRootFile;
        argv = [ "${command}" ] ++ options;
      });
      runner = toolPkgs.writeShellApplication {
        name = "generate-${name}";
        runtimeInputs = [ toolPkgs.diffutils ];
        text = ''
          exec ${toolPkgs.python3}/bin/python3 -I ${./generated.py} ${settings} "$@"
        '';
      };
    in
    {
      inherit files runner;
    };
  groups = lib.mapAttrs entry entries;
  files = lib.concatMap (group: group.files) (lib.attrValues groups);
  outputs = lib.genAttrs files (_: true);
  hasOutputParent = path: path != "." && (outputs ? ${path} || hasOutputParent (dirOf path));
  named =
    prefix: f: lib.mapAttrs' (name: group: lib.nameValuePair "${prefix}${name}" (f name group)) groups;
in
assert lib.assertMsg (
  length files == length (lib.attrNames outputs)
  && lib.all (file: !(hasOutputParent (dirOf file))) files
) "generated: each output must be a distinct file and cannot be another output's parent";
{
  inherit files;
  apps = named "generate-" (
    _: group: {
      type = "app";
      program = lib.getExe group.runner;
    }
  );
  checkers = named "generated-" (
    _: group: {
      command = lib.getExe group.runner;
      options = [ "--check" ];
    }
  );
  coverage = named "lint:generated-" (
    name: group: {
      includes = group.files;
      exact = true;
      kind = "freshness";
      description = "Compare committed output with generate-${name}";
    }
  );
}
