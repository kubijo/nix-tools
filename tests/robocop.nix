{
  api,
  lib,
  system,
  toolPkgs,
}:
let
  inherit (builtins) tryEval;
  src = ./fixtures/fmt/robocop/out;
  project = args: api.configure ({ inherit system toolPkgs src; } // args);
  package = toolPkgs.callPackage ./robocop-package.nix { };
  configured =
    policy:
    project {
      treeRootFile = "pyproject.toml";
      format.robocop = {
        inherit package;
        cacheInputs = [ policy ];
      };
      lint.robocop.exe = lib.getExe' package "robocop";
    };
  base = configured (src + "/pyproject.toml");
  filtered = project {
    treeRootFile = "pyproject.toml";
    format.robocop = {
      inherit package;
      extraOptions = [
        "--force-exclude"
        "--exclude"
        "skip/*.resource"
      ];
    };
  };
  sixSpacePolicy =
    skipKeywords:
    toolPkgs.writeText "pyproject.toml" ''
      [tool.robocop]
      cache = true
      cache_dir = ".tmp/robocop"

      [tool.robocop.format]
      select = ["NormalizeSeparators"]
      overwrite = false
      check = true
      output = "redirected.robot"
      space_count = 6
      ${lib.optionalString skipKeywords ''skip_sections = ["keywords"]''}
    '';
in
assert !(project { }).formatter.selection.formatters ? robocop;
assert (tryEval (project { }).apps.lint.program).success;
assert !(tryEval (project { format.robocop = true; }).apps.format.program).success;
assert !(tryEval (project { lint.robocop = true; }).apps.lint.program).success;
toolPkgs.runCommandLocal "robocop-consumer" { nativeBuildInputs = [ toolPkgs.gitMinimal ]; } ''
  export HOME="$TMPDIR" XDG_CACHE_HOME="$TMPDIR/cache"
  cp -r ${src} work && chmod -R u+w work && cd work
  git init -q
  git add .
  ${base.apps.format.program} --ci
  ${base.apps.lint.program}
  ${base.apps.coverage.program} --json | ${lib.getExe toolPkgs.jq} -e '
    [.files[] | select(.path == "greeting.robot" or .path == "words.resource")] |
    length == 2 and all(.[]; .format == [{"name":"robocop","kind":"format"}]
      and .lint == [{"name":"robocop","kind":"semantic"}])'

  # Changing only skip_sections must invalidate formatting on an untouched file.
  cp ${sixSpacePolicy true} pyproject.toml
  ${(configured (sixSpacePolicy true)).apps.format.program}
  grep -Fx '    RETURN    Hello' words.resource
  cp ${sixSpacePolicy false} pyproject.toml
  ${(configured (sixSpacePolicy false)).apps.format.program}
  grep -Fx '      RETURN      Hello' words.resource
  ${(configured (sixSpacePolicy false)).apps.format.program} --stdin new/suites/words.resource \
    < ${src}/words.resource > "$TMPDIR/editor.resource"
  cmp words.resource "$TMPDIR/editor.resource"
  test ! -e new
  test ! -e redirected.robot

  # Native glob and Git ignore selection must use the advisory directory.
  mkdir -p skip git-skip
  printf '/words.resource\n' > git-skip/.gitignore
  for file in skip/words.resource git-skip/words.resource; do
    cp ${src}/words.resource "$file"
    ${filtered.apps.format.program} --walk filesystem "$file"
    cmp ${src}/words.resource "$file"
    ${filtered.apps.format.program} --stdin "$file" < ${src}/words.resource > "$TMPDIR/editor.resource"
    cmp "$file" "$TMPDIR/editor.resource"
  done

  # A shared config may enable editor auto-fixes and a zero exit status.
  printf '\n[tool.robocop.lint]\nfix = true\nexit_zero = true\n' >> pyproject.toml
  sed -i '/^Documentation /d' words.resource
  cp words.resource "$TMPDIR/before-lint"
  if ${base.apps.lint.program} > "$TMPDIR/lint.log" 2>&1; then
    echo "Robocop accepted a resource missing its documentation" >&2
    exit 1
  fi
  grep -F DOC04 "$TMPDIR/lint.log"
  grep -F LEN09 "$TMPDIR/lint.log"
  cmp "$TMPDIR/before-lint" words.resource
  touch "$out"
''
