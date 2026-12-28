{
  api,
  system,
  toolPkgs,
}:
let
  project =
    ignoreC: ignoreCs:
    let
      src = toolPkgs.runCommandLocal "clang-project" { } ''
        mkdir -p "$out/native"
        printf '{ }\n' > "$out/flake.nix"
        printf 'BasedOnStyle: LLVM\n' > "$out/.clang-format"
        printf 'int   count;\n' > "$out/native/sample.c"
        printf 'class   Sample {}\n' > "$out/Sample.cs"
        printf '%s\n' '${if ignoreC then "sample.c" else ""}' > "$out/native/.clang-format-ignore"
        printf '%s\n' '${if ignoreCs then "Sample.cs" else ""}' > "$out/.clang-format-ignore"
      '';
      configured = api.configure {
        inherit system toolPkgs src;
        format = {
          cpp = {
            package = toolPkgs.llvmPackages.clang-unwrapped;
            extraIncludes = [ "*.java" ];
          };
          csharp.package = toolPkgs.llvmPackages.clang-unwrapped;
        };
      };
    in
    assert
      configured.formatter.selection.formatters.cpp.includes == [
        "*.c"
        "*.h"
        "*.cc"
        "*.cpp"
        "*.cxx"
        "*.hh"
        "*.hpp"
        "*.hxx"
        "*.java"
      ];
    {
      inherit src;
      format = configured.apps.format.program;
    };
  before = project true true;
  nestedChanged = project false true;
  after = project false false;
in
toolPkgs.runCommandLocal "clang-ignore-cache" { } ''
  export HOME="$TMPDIR" XDG_CACHE_HOME="$TMPDIR/cache"
  cp -r ${before.src} work && chmod -R u+w work && cd work
  ${before.format}
  for file in native/sample.c Sample.cs; do
    cmp "$file" "${before.src}/$file"
    ${before.format} --stdin "$file" < "$file" > "$TMPDIR/editor"
    cmp "$file" "$TMPDIR/editor"
  done
  cp ${nestedChanged.src}/native/.clang-format-ignore native/.clang-format-ignore
  ${nestedChanged.format}
  grep -Fx 'int count;' native/sample.c
  cmp Sample.cs ${before.src}/Sample.cs
  cp ${after.src}/.clang-format-ignore .clang-format-ignore
  ${after.format}
  grep -F 'class Sample' Sample.cs
  touch "$out"
''
