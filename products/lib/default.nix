{
  lib,
  nix-gritql,
  toolPkgsFor,
  pythonEnvsFor,
  supportedSystems ? null,
}:
let
  options = import ./options.nix { inherit lib; };
in
{
  # The only way in: each primitive behind it carries part of a guarantee.
  configure = import ./configure.nix {
    inherit
      lib
      nix-gritql
      supportedSystems
      toolPkgsFor
      pythonEnvsFor
      ;
  };

  # Available before `configure`, so custom splices need no dummy project or foreign nixpkgs.
  inherit toolPkgsFor;
  packagesFor = toolPkgs: {
    sift-lisp = toolPkgs.callPackage ../packages/sift-lisp.nix { };
    # Locally packaged tools unavailable from the selected nixpkgs set.
    debputy = toolPkgs.callPackage ../packages/debputy.nix { };
    omegasort = toolPkgs.callPackage ../packages/omegasort.nix { };
    dirspec = toolPkgs.callPackage ../packages/dirspec.nix {
      python = (pythonEnvsFor toolPkgs).runtime;
    };
  };
  supportedSystems = if supportedSystems == null then [ ] else supportedSystems;

  # Both exported to be extended rather than restated.
  inherit (options) defaultExcludes;

  conf = {
    sift = ../conf/sift.yaml;
    elisp = ../conf/elisp.el;
    djlint = ../conf/djlint.toml;
    salt-lint = ../conf/salt-lint.yaml;
    editorconfig = ../conf/editorconfig;
    mago = ../conf/mago.toml;
    debputy = ../conf/debputy.yaml;
    biome = ../conf/biome.json;
    taplo = ../conf/taplo.toml;
    yamlfmt = ../conf/yamlfmt.yml;
    yamllint = ../conf/yamllint.yml;
    ruff = ../conf/ruff.toml;
    prettier = ../conf/prettier.json;
  };
}
