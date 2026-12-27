{ toolPkgs }:
{
  cpp = {
    package = toolPkgs.llvmPackages.clang-unwrapped;
    includes = [
      "*.c"
      "*.cpp"
      "*.h"
      "*.java"
    ];
    extraOptions = [ "--style={BasedOnStyle: LLVM, IndentWidth: 4, ColumnLimit: 100}" ];
  };
}
