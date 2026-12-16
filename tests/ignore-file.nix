{
  api,
  lib,
  system,
  toolPkgs,
}:
let
  inherit (builtins) tryEval;
  project =
    format:
    api.configure {
      inherit system toolPkgs;
      src = ./fixtures/coverage;
      exclude = [ "vendor/**" ];
      inherit format;
    };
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
