{ toolPkgs }:
{
  cpp.package = toolPkgs.llvmPackages.clang-unwrapped;
  csharp.package = toolPkgs.llvmPackages.clang-unwrapped;
}
