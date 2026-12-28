{ toolPkgs }:
{
  robocop = {
    package = toolPkgs.callPackage ../../robocop-package.nix { };
    cacheInputs = [ ../../fixtures/fmt/robocop/in/pyproject.toml ];
  };
}
