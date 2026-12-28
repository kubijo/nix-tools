{
  lib,
  toolPkgs,
  src ? null,
}:
let
  inherit (builtins)
    length
    path
    throw
    toString
    ;
  globs = [
    "*.robot"
    "*.resource"
  ];
  requiredPackage =
    phase:
    throw "${phase}.robocop needs a Robocop executable. Supply ${phase}.robocop.package (for example your development Python environment) or ${phase}.robocop.exe.";
  projectPolicy =
    file:
    let
      root = "${toString src}/";
      value = if lib.isPath file then lib.removePrefix root (toString file) else file;
      parts = lib.filter (part: part != ".") (lib.splitString "/" value);
      relative = lib.concatStringsSep "/" parts;
    in
    assert lib.assertMsg (
      src != null
      && lib.isString value
      && parts != [ ]
      && lib.all (
        part:
        !(lib.elem part [
          ""
          ".."
        ])
      ) parts
    ) "robocop.configFile must name a file inside src; use a Nix path or a project-relative string";
    {
      flags = [
        "--config"
        relative
      ];
      # Robocop must open the checkout path for relative imports and cache_dir.
      # Only the file contents are needed to invalidate treefmt's cache.
      input =
        if lib.isDerivation src && !(lib.isPath file) then
          "${src}/${relative}"
        else
          path {
            name = "robocop-config.toml";
            path = if lib.isPath file then file else "${toString src}/${relative}";
          };
    };
in
{
  checker = {
    package = requiredPackage "lint";
    binary = "robocop";
    options = [ "check" ];
    configFlag = file: (projectPolicy file).flags;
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
      extraIncludes ? [ ],
      exclude ? [ ],
      priority ? 0,
      options ? [ "format" ],
      extraOptions ? [ ],
      configFile ? null,
      cacheInputs ? [ ],
    }:
    let
      policy = projectPolicy configFile;
      argv = [ "${exe}" ] ++ options ++ lib.optionals (configFile != null) policy.flags ++ extraOptions;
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
        cacheInputs = [ exe ] ++ lib.optional (configFile != null) policy.input ++ cacheInputs;
        includes = includes ++ extraIncludes;
        inherit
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
