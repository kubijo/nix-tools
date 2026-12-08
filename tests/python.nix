{
  lib,
  toolPkgs,
  python,
  system,
}:
let
  source = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../pyproject.toml
      ../justfile
      ../maintenance/just
      (lib.fileset.fileFilter (file: file.hasExt "py") ../maintenance)
      (lib.fileset.fileFilter (file: file.hasExt "py" || file.hasExt "pyi") ../products/lib)
      (lib.fileset.fileFilter (file: file.hasExt "py" || file.hasExt "pyi") ../examples)
      (lib.fileset.difference (lib.fileset.fileFilter (
        file: file.hasExt "py" || file.hasExt "pyi"
      ) ./.) ./fixtures)
    ];
  };
  maintenanceLauncher = import ../maintenance/package.nix { inherit toolPkgs python; };
  checker =
    (import ../products/lib/checker.nix {
      inherit lib;
      toolPkgsFor = _: toolPkgs;
    })
      {
        inherit system toolPkgs;
        treeRootFile = "pyproject.toml";
        nix = false;
        shell = false;
        yaml = false;
        workflows = false;
        basedpyright.projects.nix-tools = {
          configFile = "pyproject.toml";
          reporter = "rich";
          inherit python;
        };
      };
in
{
  maintenance-cli =
    toolPkgs.runCommandLocal "maintenance-cli"
      {
        nativeBuildInputs = [
          toolPkgs.gitMinimal
          toolPkgs.just
        ];
      }
      ''
        ${python}/bin/python ${source}/tests/maintenance/commands_test.py
        ${python}/bin/python ${source}/tests/maintenance/just_test.py ${lib.getExe maintenanceLauncher}
        touch "$out"
      '';

  basedpyright-report = toolPkgs.runCommandLocal "basedpyright-report" { } ''
    ${python}/bin/python ${./basedpyright_report_test.py} ${source}/products/lib/basedpyright_report.py
    touch "$out"
  '';

  coverage-cli =
    toolPkgs.runCommandLocal "coverage-cli"
      {
        nativeBuildInputs = [ toolPkgs.gitMinimal ];
      }
      ''
        ${python}/bin/python ${source}/tests/coverage_cli_test.py ${source}/products/lib
        touch "$out"
      '';

  python-typing = toolPkgs.runCommandLocal "python-typing" { } ''
    cp -r ${source} work
    chmod -R u+w work
    cd work
    ${lib.getExe checker}
    touch "$out"
  '';
}
