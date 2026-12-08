rec {
  # Formatting a fixture would "fix" its input and rewrite its golden to match.
  fixtures = "tests/fixtures/**";

  exclude = [
    fixtures
    # Example inputs retain their contents and permissions.
    "examples/dirspec/tree/**"
    # Kept byte-exact as the Unlicense publishes it.
    "LICENSE.txt"
  ];

  # Audit the supported tool set, including tools not enabled on this repository's files.
  # A current nixpkgs input does not imply that each packaged tool is current upstream.
  outdated =
    toolPkgs:
    let
      github = name: repo: {
        package = toolPkgs.${name};
        inherit repo;
      };
      registry = provider: name: project: {
        package = toolPkgs.${name};
        inherit provider project;
      };
    in
    {
      enable = true;
      githubActions = true;
      uv = true;
      releases = {
        actionlint = github "actionlint" "rhysd/actionlint";
        ast-grep = github "ast-grep" "ast-grep/ast-grep";
        basedpyright = registry "pypi" "basedpyright" "basedpyright";
        biome = registry "npm" "biome" "@biomejs/biome";
        buf = github "buf" "bufbuild/buf";
        caddy = github "caddy" "caddyserver/caddy";
        cargo-outdated = github "cargo-outdated" "kbknapp/cargo-outdated";
        deadnix = github "deadnix" "astro/deadnix" // {
          tags = true;
        };
        debputy = {
          package = toolPkgs.callPackage ./debputy.nix { };
          provider = "git";
          url = "https://salsa.debian.org/debian/debputy.git";
          tagPattern = ''(?:archive/)?debian/(?P<version>[0-9]+(?:\.[0-9]+)+)'';
        };
        deptry = registry "pypi" "deptry" "deptry";
        djlint = registry "pypi" "djlint" "djlint";
        editorconfig-checker = github "editorconfig-checker" "editorconfig-checker/editorconfig-checker";
        fd = github "fd" "sharkdp/fd";
        gettext = {
          package = toolPkgs.gettext;
          provider = "git";
          url = "https://git.savannah.gnu.org/git/gettext.git";
        };
        just = github "just" "casey/just";
        libxml2 = {
          package = toolPkgs.libxml2;
          provider = "git";
          url = "https://gitlab.gnome.org/GNOME/libxml2.git";
        };
        lychee = registry "crates" "lychee" "lychee";
        mago = github "mago" "carthage-software/mago";
        mdformat = registry "pypi" "mdformat" "mdformat";
        nixfmt = github "nixfmt" "NixOS/nixfmt";
        nvchecker = registry "pypi" "nvchecker" "nvchecker";
        oxipng = github "oxipng" "oxipng/oxipng";
        phpstan = github "phpstan" "phpstan/phpstan";
        prettier = registry "npm" "prettier" "prettier";
        ruff = registry "pypi" "ruff" "ruff";
        salt-lint = registry "pypi" "salt-lint" "salt-lint";
        shellcheck = github "shellcheck" "koalaman/shellcheck";
        shfmt = github "shfmt" "mvdan/sh";
        sift-lisp = {
          package = toolPkgs.callPackage ./sift-lisp.nix { };
          repo = "jjba23/sift";
        };
        sqlfluff = registry "pypi" "sqlfluff" "sqlfluff";
        statix = github "statix" "molybdenumsoftware/statix" // {
          tags = true;
        };
        svgo = registry "npm" "svgo" "svgo";
        taplo = github "taplo" "tamasfe/taplo";
        treefmt = github "treefmt" "numtide/treefmt";
        uv = registry "pypi" "uv" "uv";
        yamlfmt = github "yamlfmt" "google/yamlfmt";
        yamllint = registry "pypi" "yamllint" "yamllint";
      };
    };
}
