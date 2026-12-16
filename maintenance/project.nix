{
  self,
  api,
  toolPkgs,
  system,
}:
# Exercise the public entrypoint exactly as a consuming repository would.
api.configure {
  inherit system;
  src = self;
  exclude = [
    "tests/fixtures/**"
    "examples/dirspec/tree/**"
    "LICENSE.txt"
  ];
  format = {
    elisp = true;
    ignoreFile.files = [ ".gitignore" ];
    python.configFile = ../pyproject.toml;
    javascript = true;
    whitespace.includes = [
      "products/conf/editorconfig"
      "tests/conf/editorconfig"
      "tests/conf/editorconfig-sections"
    ];
  };
  lint = {
    elisp.configFile = toolPkgs.writeText "sift-lint.yaml" "severity: error\ndownload-sources: false\n";
    python.configFile = ../pyproject.toml;
    deptry.projects.nix-tools.sourceRoots = [
      "maintenance"
      "products/lib"
      "products/lib/outdated"
      "examples"
    ];
    javascript = true;
  };
  coverage.projectChecks."lint:deptry-nix-tools" = {
    includes = [
      "maintenance/**/*.py"
      "products/lib/**/*.py"
      "examples/**/*.py"
    ];
    exclude = [
      "products/lib/debian-tool.py"
      "products/lib/whitespace.py"
    ];
    kind = "semantic";
    description = "Python imports and declared dependencies for maintenance, products, and examples";
  };
  outdated = import ./outdated.nix toolPkgs;
}
