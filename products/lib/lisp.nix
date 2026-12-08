{
  lib,
  toolPkgs,
  emacs ? null,
}:
let
  options = import ./options.nix { inherit lib; };
  profiles = {
    elisp = {
      dialect = "elisp";
      includes = [ "*.el" ];
    };
    commonLisp = {
      dialect = "cl";
      includes = [
        "*.lisp"
        "*.cl"
        "*.asd"
        "*.lsp"
      ];
    };
    scheme = {
      dialect = "scheme";
      includes = [
        "*.scm"
        "*.ss"
        "*.sld"
        "*.sps"
      ];
    };
    racket = {
      dialect = "racket";
      includes = [
        "*.rkt"
        "*.rktd"
        "*.rktl"
      ];
    };
  };
  sift = toolPkgs.callPackage ../packages/sift-lisp.nix { };
  siftFormat = (import ./rewrite-on-diff.nix { toolPkgsFor = _: toolPkgs; }) {
    system = toolPkgs.stdenv.hostPlatform.system;
    name = "sift-format";
    allowEmpty = true;
    render = src: dst: ''NO_COLOR=1 "$tool" "''${args[@]}" -- ${src} > ${dst}'';
  };
  nativeOptions =
    {
      byteCompile ? false,
      checkdoc ? false,
      packageLint ? false,
    }:
    assert lib.assertMsg (lib.all lib.isBool [
      byteCompile
      checkdoc
      packageLint
    ]) "lint.elisp.native checks must be booleans";
    {
      inherit byteCompile checkdoc packageLint;
    };
  resolve =
    phase: name: value:
    let
      raw = if lib.isBool value then { enable = value; } else { enable = true; } // value;
      special =
        if name == "elisp" then
          [
            "backend"
            "native"
            "loadPath"
          ]
        else
          [ ];
      opts = options.toggle (
        if phase == "format" then options.formatterOptions else options.fileCheckerOptions
      ) (removeAttrs raw special);
      backend = raw.backend or "sift";
      native = nativeOptions (raw.native or { });
      useNative = phase == "lint" && lib.any (x: x) (lib.attrValues native);
      loadPath = raw.loadPath or [ ];
      nativeEmacs =
        assert lib.assertMsg (
          emacs != null
        ) "Lisp native tooling requires top-level emacs = pkgs.emacs-nox;";
        (toolPkgs.emacsPackagesFor emacs).emacsWithPackages (
          epkgs:
          lib.optional (phase == "format") epkgs.elisp-autofmt
          ++ lib.optional native.packageLint epkgs.package-lint
        );
      tool =
        if opts.exe != null then
          opts.exe
        else
          lib.getExe' (
            if opts.package != null then
              opts.package
            else if backend == "elisp-autofmt" then
              nativeEmacs
            else
              sift
          ) (if backend == "elisp-autofmt" then "emacs" else "sift");
      configFile =
        if opts.configFile != null then
          opts.configFile
        else if backend == "elisp-autofmt" then
          ../conf/elisp.el
        else
          ../conf/sift.yaml;
      settings = toolPkgs.writeText "lisp-${phase}-${name}.json" (
        builtins.toJSON {
          inherit
            backend
            tool
            loadPath
            native
            ;
          inherit (profiles.${name}) dialect;
          configFile = "${configFile}";
          emacs = if useNative then lib.getExe nativeEmacs else null;
          script = "${./lisp-native.el}";
          python = "${import ./runtime-python.nix toolPkgs}/bin/python";
        }
      );
      # Every changing input is in argv:
      # treefmt does not hash executable store paths.
      isSiftFormat = phase == "format" && backend == "sift";
      command =
        if isSiftFormat then
          lib.getExe siftFormat
        else
          toolPkgs.writeShellScript "lisp-runner" ''exec "$@"'';
      argv =
        if isSiftFormat then
          [
            tool
            "format"
            "--stdout"
            "--dialect"
            profiles.${name}.dialect
            "--config"
            "${configFile}"
            "--"
          ]
        else
          [
            "${import ./runtime-python.nix toolPkgs}/bin/python"
            "${./lisp.py}"
            settings
          ];
      excludes =
        lib.optionals (name == "scheme") (
          if phase == "format" then
            [
              "queries/**"
              "**/queries/**"
            ]
          else
            [ "queries" ]
        )
        ++ opts.exclude;
    in
    assert lib.assertMsg (
      phase == "format" || !(raw ? backend)
    ) "lint.elisp has no backend option; use native checks";
    assert lib.assertMsg (phase == "lint" || !(raw ? native)) "format.elisp has no native checks";
    assert lib.assertMsg (
      lib.elem backend [
        "sift"
        "elisp-autofmt"
      ]
      && (name == "elisp" || backend == "sift")
    ) "Unsupported Lisp formatter backend";
    assert lib.assertMsg (
      (opts.options or null) == null && opts.extraOptions == [ ]
    ) "Lisp tools own their invocation; use configFile instead of options or extraOptions";
    assert lib.assertMsg (!opts.enable || builtins.getContext "${configFile}" != { })
      "Lisp configFile must be a Nix path or derivation output so configuration changes invalidate the cache";
    assert lib.assertMsg (
      lib.isList loadPath && lib.all lib.isString loadPath
    ) "elisp.loadPath must be a list of relative directories";
    if !opts.enable then
      null
    else
      {
        inherit command;
        options = argv;
        includes = if opts.includes != null then opts.includes else profiles.${name}.includes;
      }
      // (
        if phase == "format" then
          {
            excludes = options.toTreefmtExcludes excludes;
            priority = if opts.priority != null then opts.priority else 0;
          }
        else
          {
            inherit name;
            inherit (opts) stdin;
            inherit excludes;
            searchPaths = [ "." ];
            batch = if opts.batch != null then opts.batch else true;
          }
      );
in
phase: values: lib.filterAttrs (_: value: value != null) (lib.mapAttrs (resolve phase) values)
