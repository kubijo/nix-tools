{ toolPkgs }:
{
  cpp = {
    package = toolPkgs.llvmPackages.clang-unwrapped;
    extraIncludes = [ "*.java" ];
    extraOptions = [ "--style={BasedOnStyle: LLVM, IndentWidth: 4, ColumnLimit: 100}" ];
  };
}
