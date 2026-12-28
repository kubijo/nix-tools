{ lib, toolPkgs }:
let
  inherit (builtins) length throw toString;
  globs = [
    "*.robot"
    "*.resource"
  ];
  requiredPackage =
    phase:
    throw "${phase}.robocop needs a Robocop executable. Supply ${phase}.robocop.package (for example your development Python environment) or ${phase}.robocop.exe.";
in
{
  checker = {
    package = requiredPackage "lint";
    binary = "robocop";
    options = [ "check" ];
    finalOptions = [
      "--no-fix"
      "--no-exit-zero"
    ];
    includes = globs;
    batch = true;
  };

  # Let Robocop discover configuration in the checkout. Its relative paths,
  # including cache_dir and rule imports, are relative to the config file.
  formatter =
    resolveCustom:
    {
      enable ? true,
      package ? requiredPackage "format",
      exe ? lib.getExe' package "robocop",
      includes ? globs,
      exclude ? [ ],
      priority ? 0,
      options ? [ "format" ],
      extraOptions ? [ ],
      cacheInputs ? [ ],
    }:
    let
      argv = [ "${exe}" ] ++ options ++ extraOptions;
      source = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          ./editor_buffer.py
          ./robocop_format.py
        ];
      };
      spec = resolveCustom {
        command = toolPkgs.writeShellScript "robocop-format" ''
          exec ${toolPkgs.python3}/bin/python3 -E -s ${source}/robocop_format.py \
            ${toString (length argv)} ${lib.escapeShellArgs argv} "$@"
        '';
        cacheInputs = [ exe ] ++ cacheInputs;
        inherit
          includes
          exclude
          priority
          ;
      };
    in
    lib.optionalAttrs enable {
      robocop = spec // {
        stdin-options = spec.options ++ [
          "--stdin"
          "$path"
        ];
      };
    };
}
