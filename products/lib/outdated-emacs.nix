{
  lib,
  toolPkgs,
  emacs ? null,
}:
value:
let
  checked =
    schema: value:
    assert lib.assertMsg (
      lib.isAttrs value && lib.all (key: builtins.functionArgs schema ? ${key}) (lib.attrNames value)
    ) "outdated.emacs: unsupported configuration option";
    schema value;
  options =
    {
      enable ? true,
      projects ? { },
    }:
    {
      inherit enable projects;
    };
  cfg = checked options (if lib.isBool value then { enable = value; } else value);
  mapping =
    predicate: value: value == null || (lib.isAttrs value && lib.all predicate (lib.attrValues value));
  project =
    {
      root,
      manager,
      package ? null,
      exe ? null,
      packageDir ? null,
      archives ? null,
      archivePriorities ? null,
      pins ? null,
    }:
    assert lib.assertMsg (
      lib.isString root
      && root != ""
      && !(lib.hasPrefix "/" root)
      && !(lib.elem ".." (lib.splitString "/" root))
    ) "outdated.emacs: root must be repository-relative without parent traversal";
    assert lib.assertMsg (lib.elem manager [
      "eask"
      "eldev"
      "packageEl"
    ]) "outdated.emacs: unsupported manager";
    assert lib.assertMsg (emacs != null) "outdated.emacs requires top-level emacs = pkgs.emacs-nox;";
    assert lib.assertMsg (
      manager != "packageEl"
      || (lib.isString packageDir && packageDir != "" && archives != null && archives != { })
    ) "outdated.emacs packageEl requires packageDir and nonempty archives";
    assert lib.assertMsg (
      packageDir == null || lib.isString packageDir
    ) "outdated.emacs.packageDir must be a string";
    assert lib.assertMsg (
      mapping (v: lib.isString v && v != "") archives
      && mapping lib.isInt archivePriorities
      && mapping lib.isString pins
    ) "outdated.emacs: invalid archives, archivePriorities or pins";
    assert lib.assertMsg (
      (exe == null || lib.isString exe || builtins.isPath exe)
      && (package == null || lib.isDerivation package)
    ) "outdated.emacs: package must be a derivation and exe an executable path";
    let
      guardedEmacs = toolPkgs.writeShellScript "outdated-emacs" ''
        # Emacs processes --script before --load, regardless of argument order.
        # Use its internal spelling so the guard runs before manager startup,
        # preserving Eask's script-path detection in command-line-args.
        args=()
        for arg in "$@"; do
          case "$arg" in
            --script) args+=(--batch -scriptload) ;;
            --script=*) args+=(--batch -scriptload "''${arg#--script=}") ;;
            *) args+=("$arg") ;;
          esac
        done
        exec ${lib.getExe emacs} --quick --load ${./outdated/emacs-guard.el} "''${args[@]}"
      '';
      eldevSource = (toolPkgs.emacsPackagesFor emacs).eldev.src;
      eldev = toolPkgs.writeShellScriptBin "eldev" ''
        export ELDEV_LOCAL=${eldevSource}
        exec ${eldevSource}/bin/eldev "$@"
      '';
      managerExe =
        if manager == "packageEl" then
          null
        else if exe != null then
          exe
        else
          lib.getExe' (
            if package != null then
              package
            else if manager == "eask" then
              toolPkgs.eask-cli
            else
              eldev
          ) (if manager == "eask" then "eask" else "eldev");
    in
    {
      inherit root;
      config = toString (
        toolPkgs.writeText "emacs-project.json" (
          builtins.toJSON {
            inherit
              manager
              packageDir
              archives
              archivePriorities
              pins
              ;
            exe = managerExe;
            emacs = toString guardedEmacs;
          }
        )
      );
    };
in
assert lib.assertMsg (lib.isBool cfg.enable) "outdated.emacs.enable must be boolean";
assert lib.assertMsg (
  !cfg.enable || (lib.isAttrs cfg.projects && cfg.projects != { })
) "outdated.emacs.projects must be nonempty";
{
  inherit (cfg) enable;
  projects =
    if !cfg.enable then
      { }
    else
      lib.mapAttrs (
        name: value:
        assert lib.assertMsg (
          builtins.match "[A-Za-z0-9][A-Za-z0-9_-]{0,63}" name != null
        ) "outdated.emacs: invalid project name";
        checked project value
      ) cfg.projects;
}
