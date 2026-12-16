{
  api,
  lib,
  system,
  toolPkgs,
}:
let
  inherit (builtins) tryEval;
  projectFor =
    src: format:
    api.configure {
      inherit system toolPkgs src;
      exclude = [ "vendor/**" ];
      inherit format;
    };
  project = projectFor ./fixtures/coverage;
  files = [
    ".gitignore"
    "nested dir/.gitignore"
    "nested dir/.ignore"
    "nested dir/.rgignore"
    "nested dir/.fdignore"
    "nested dir/.prettierignore"
    "nested dir/[ab]/.gitignore"
    "vendor/.gitignore"
    "package/.npmignore"
    "package/.dockerignore"
    "package/build.Dockerfile.dockerignore"
    "package/.containerignore"
  ];
  formatter = lib.getExe (project { ignoreFile = { inherit files; }; }).formatter;
  gitFiles = [
    ".gitignore"
    "ref/.gitignore"
    "devices/xiaomi/fan/ref/.gitignore"
    "devices/xiaomi/fan/ref/sub/.gitignore"
    "nested dir/deeper/.gitignore"
    "vendor/.gitignore"
    "thirdparty/ref/.gitignore"
  ];
  selected = [
    "packages/cli/.npmignore"
    "containers/app.Dockerfile.dockerignore"
    ".rgignore"
    "nested dir/.rgignore"
    "déa/.npmignore"
    "overlap/abbc/.npmignore"
    "class/ça/.npmignore"
    "brackets/[ab]/.npmignore"
  ];
  unmatched = [
    "packages/.npmignore"
    "packages/cli/sub/.npmignore"
    "containers/deep/app.Dockerfile.dockerignore"
    "overlap/abc/.npmignore"
    "class/éa/.npmignore"
    "brackets/a/.npmignore"
    "tasks.txt"
  ];
  patternSource = toolPkgs.runCommandLocal "ignore-pattern-source" { } ''
    mkdir "$out"
    cd "$out"
    touch flake.nix
    for file in ${lib.escapeShellArgs (gitFiles ++ selected ++ unmatched)}; do
      mkdir -p "$(dirname "$file")"
      printf '%s\n' z a > "$file"
    done
    ln -s packages/cli linked
  '';
  patternProjectFor = projectFor patternSource;
  recursiveGit =
    lib.getExe
      (patternProjectFor { ignoreFile.patterns = [ "**/.gitignore" ]; }).formatter;
  patternProject = patternProjectFor {
    ignoreFile.exclude = [ "thirdparty/**" ];
    ignoreFile.patterns = [
      "**/ref/**/.gitignore"
      "**/**/.rgignore"
      "packages/*/.npmignore"
      "containers/*.Dockerfile.dockerignore"
      "d?a/.npmignore"
      "overlap/ab**bc/.npmignore"
      "class/[!é]?/.npmignore"
      "brackets/[[]ab]/.npmignore"
      "linked/.npmignore"
      "{tasks.txt,*.dockerignore"
    ];
  };
  byPattern = lib.getExe patternProject.formatter;
  noMatches =
    lib.getExe
      (patternProjectFor { ignoreFile.patterns = [ "missing/*/.npmignore" ]; }).formatter;
  off = (project { }).formatter;
  scoped =
    (project {
      ignoreFile = { inherit files; };
      exclude = [ "nested dir/**" ];
    }).formatter;
  selection = opts: (project { ignoreFile = opts; }).formatter.selection;
  activeGroups =
    selected: lib.filter (lib.hasPrefix "ignoreFile-") (lib.attrNames selected.formatters);
  valid = value: (tryEval (activeGroups (selection value))).success;
  prettierOnly = selection {
    files = [
      "./.prettierignore"
      ".prettierignore"
    ];
  };
  dockerMatcher = toolPkgs.fetchFromGitHub {
    owner = "moby";
    repo = "patternmatcher";
    tag = "v0.6.1";
    hash = "sha256-Oj3pxvOxwUnKpRXC7eNz4VECOzmwAMFgboqK06aKu3U=";
  };
in
assert activeGroups off.selection == [ ];
assert lib.elem ".gitignore" off.selection.excludes;
assert lib.elem ".gitignore" prettierOnly.excludes;
assert prettierOnly.formatters.ignoreFile-git.includes == [ ".prettierignore" ];
assert
  activeGroups (selection {
    files = [ "package/.npmignore" ];
  }) == [ "ignoreFile-npm" ];
assert !valid true;
assert !valid { files = [ "../.gitignore" ]; };
assert !valid { files = [ "/.gitignore" ]; };
assert !valid { files = [ "README.md" ]; };
assert !valid { patterns = [ "../**/.gitignore" ]; };
assert !valid { patterns = [ "/**/.gitignore" ]; };
assert !valid { patterns = [ "**/*ignore" ]; };
toolPkgs.runCommandLocal "fmt-ignore-file"
  {
    nativeBuildInputs = [
      toolPkgs.gitMinimal
      toolPkgs.go
      toolPkgs.nodejs_24
      toolPkgs.jq
    ];
  }
  ''
    export HOME="$TMPDIR"
    (cd ${dockerMatcher} && GOPROXY=off GOTOOLCHAIN=local go build -o "$TMPDIR/docker-match" ${./fixtures/ignore-file/docker-match.go})
    git init -q work
    cd work
    printf '{}\n' > flake.nix
    mkdir -p 'nested dir/deeper' 'nested dir/[ab]' 'nested dir/a' vendor
    printf '%s\n' z a "" '# Logs' '*.log' '!keep.log' '*.log' > .gitignore
    printf '%s\n' '\#literal' '\!literal' 'name\ ' >> .gitignore
    printf '%s\n' z a > 'nested dir/.gitignore'
    cp 'nested dir/.gitignore' 'nested dir/deeper/.gitignore'
    cp 'nested dir/.gitignore' 'nested dir/[ab]/.gitignore'
    cp 'nested dir/.gitignore' 'nested dir/a/.gitignore'
    cp 'nested dir/.gitignore' vendor/.gitignore
    for file in .ignore .rgignore .fdignore .prettierignore; do
      cp 'nested dir/.gitignore' "nested dir/$file"
    done
    chmod 644 .gitignore
    git add .
    git add -f -- 'nested dir/a/.gitignore'

    paths=(a z keep.log other.log '!literal' '#literal' 'name ' name visible)
    git check-ignore --no-index -- "''${paths[@]}" > ../before
    ${formatter} --no-cache
    git check-ignore --no-index -- "''${paths[@]}" > ../after
    cmp ../before ../after

    printf '%s\n' a z "" '# Logs' '*.log' '!keep.log' '\!literal' '\#literal' '*.log' 'name\ ' > ../expected
    cmp ../expected .gitignore
    printf '%s\n' a z | cmp - 'nested dir/.gitignore'
    for file in .ignore .rgignore .fdignore .prettierignore; do
      cmp 'nested dir/.gitignore' "nested dir/$file"
    done
    cmp 'nested dir/.gitignore' 'nested dir/[ab]/.gitignore'
    cmp vendor/.gitignore 'nested dir/deeper/.gitignore'
    cmp vendor/.gitignore 'nested dir/a/.gitignore'
    printf '%s\n' z a | cmp - vendor/.gitignore
    test "$(stat -c %a .gitignore)" = 644
    touch -t 200001010000 .gitignore
    mtime=$(stat -c %y .gitignore)
    ${formatter} --ci
    test "$(stat -c %y .gitignore)" = "$mtime"

    cp vendor/.gitignore 'nested dir/.gitignore'
    ${lib.getExe scoped} --no-cache
    cmp vendor/.gitignore 'nested dir/.gitignore'

    printf '\377\n' > .gitignore
    cp .gitignore ../original
    if ${formatter} --no-cache .gitignore; then
      echo "expected invalid UTF-8 to fail" >&2
      exit 1
    fi
    cmp ../original .gitignore
    git restore .gitignore

    # A scoped glob leaves other .gitignore files under the default exclusion.
    git init -q ../patterns
    pushd ../patterns
    cp -R ${patternSource}/. .
    chmod -R u+w .
    # The source contains a symlink here. A real directory in the worktree must stay unselected.
    unlink linked
    mkdir linked
    printf '%s\n' z a > linked/.npmignore
    git add -f .
    ${noMatches} --formatters ignorefile-npm --on-unmatched=debug --no-cache packages/cli/.npmignore
    printf '%s\n' z a | cmp - packages/cli/.npmignore
    gitfiles=(${lib.escapeShellArgs gitFiles})
    ${byPattern} --no-cache "''${gitfiles[@]}"
    printf '%s\n' a z | cmp - ref/.gitignore
    cmp ref/.gitignore devices/xiaomi/fan/ref/.gitignore
    cmp ref/.gitignore devices/xiaomi/fan/ref/sub/.gitignore
    printf '%s\n' z a | cmp - .gitignore
    cmp .gitignore 'nested dir/deeper/.gitignore'
    cmp .gitignore thirdparty/ref/.gitignore
    ${recursiveGit} --no-cache "''${gitfiles[@]}"
    cmp ref/.gitignore .gitignore
    cmp ref/.gitignore 'nested dir/deeper/.gitignore'
    printf '%s\n' z a | cmp - vendor/.gitignore
    ${recursiveGit} --ci "''${gitfiles[@]}"

    selected=(${lib.escapeShellArgs selected})
    unmatched=(${lib.escapeShellArgs unmatched} linked/.npmignore)
    ${byPattern} --no-cache --on-unmatched=debug "''${selected[@]}" "''${unmatched[@]}"
    for file in "''${selected[@]}"; do
      printf '%s\n' a z | cmp - "$file"
    done
    for file in "''${unmatched[@]}"; do
      printf '%s\n' z a | cmp - "$file"
      if ${byPattern} --ci "$file" > ../unmatched.log 2>&1; then
        echo "expected $file to be unmatched" >&2
        exit 1
      fi
      grep -F "no formatter for path: $file" ../unmatched.log
    done
    ${patternProject.apps.coverage.program} --json > ../coverage.json
    jq -r '.files[] | select(any(.format[]; .name | startswith("ignoreFile-"))) | .path' ../coverage.json | sort > ../covered
    printf '%s\n' "''${selected[@]}" ref/.gitignore devices/xiaomi/fan/ref/{,sub/}.gitignore | sort | cmp - ../covered
    popd

    # Some filesystems reject non-UTF-8 names before the resolver can see them.
    mkdir ../bad-name
    if mkdir ../bad-name/$'\xff'; then
      touch ../bad-name/$'\xff'/.rgignore
      printf '%s\n' '{"formatter":{"ignoreFile-git":{"patterns":["**/.rgignore"],"includes":[]}}}' > ../patterns.json
      if ${lib.getExe' toolPkgs.python3 "python3"} ${../products/lib/ignore_file_patterns.py} ../bad-name ../patterns.json 2> ../bad-name.log; then
        echo "expected an invalid UTF-8 pathname to fail config generation" >&2
        exit 1
      fi
      grep -F 'treefmt requires a UTF-8 pathname' ../bad-name.log
    fi

    # Compare the real packaging tools' selections, including indented exceptions.
    mkdir package
    cd package
    printf '%s\n' '{"name":"ignore-test","version":"1.0.0"}' > package.json
    touch keep.log other.log keep.js ignored.js visible skip-a skip-z
    printf 'skip-z\r\nskip-a\r\n*.log\n !keep.log\n# group\n*.js\n!keep.js\n\nzzz\naaa' > .npmignore
    cp .npmignore .dockerignore
    cp .npmignore build.Dockerfile.dockerignore
    cp .npmignore .containerignore
    git add .npmignore .dockerignore build.Dockerfile.dockerignore .containerignore
    printf '*.log\r\nskip-a\r\nskip-z\n !keep.log\n# group\n*.js\n!keep.js\n\naaa\nzzz' > ../../expected
    candidates=(keep.log other.log keep.js ignored.js visible skip-a skip-z)
    pack_files() {
      npm pack --offline --dry-run --ignore-scripts --json | jq -r '.[].files[].path' | sort
    }
    pack_files > ../../npm-before
    "$TMPDIR/docker-match" .dockerignore "''${candidates[@]}" > ../../docker-before
    printf '%s\n' keep.log keep.js visible | cmp - ../../docker-before
    grep -Fx keep.log ../../npm-before
    ${formatter} --no-cache .npmignore .dockerignore build.Dockerfile.dockerignore .containerignore
    for file in .npmignore .dockerignore build.Dockerfile.dockerignore .containerignore; do
      cmp ../../expected "$file"
    done
    pack_files | cmp - ../../npm-before
    "$TMPDIR/docker-match" .dockerignore "''${candidates[@]}" | cmp - ../../docker-before
    ${formatter} --ci .npmignore .dockerignore build.Dockerfile.dockerignore .containerignore
    touch "$out"
  ''
