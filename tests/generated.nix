{
  api,
  lib,
  system,
  toolPkgs,
}:
let
  inherit (builtins) tryEval;
  src = ./fixtures/generated;
  fixture = {
    command = lib.getExe (
      toolPkgs.writeShellApplication {
        name = "make-wire";
        runtimeInputs = [ toolPkgs.coreutils ];
        text = ''
          cp "$NIX_TOOLS_SOURCE_ROOT/schema.txt" 'api[1].json'
          if [[ -f "$NIX_TOOLS_SOURCE_ROOT/omit" ]]; then exit 0; fi
          if [[ -f "$NIX_TOOLS_SOURCE_ROOT/fail" ]]; then exit 3; fi
          printf '%s\n' "$1" > nested/messages.txt
          touch scratch-only
        '';
      }
    );
    files = [
      "api[1].json"
      "nested/messages.txt"
    ];
    options = [ "one message" ];
  };
  configure =
    generated:
    api.configure {
      inherit
        system
        toolPkgs
        src
        generated
        ;
      treeRootFile = "schema.txt";
      format.exclude = [ "schema.txt" ];
    };
  project = configure { wire = fixture; };
  invalid =
    files:
    !(tryEval
      (configure {
        wire = fixture // {
          inherit files;
        };
      }).apps.lint.program
    ).success;
in
assert !((configure { }).apps ? generate-wire);
assert invalid [ ];
assert invalid [ "../outside" ];
assert invalid [ ".git/config" ];
assert invalid [
  "a"
  "a/b"
];
assert
  !(tryEval
    (configure {
      one = fixture;
      two = fixture;
    }).apps.lint.program
  ).success;
toolPkgs.runCommandLocal "generated-files"
  {
    nativeBuildInputs = [
      toolPkgs.gitMinimal
      toolPkgs.jq
    ];
  }
  ''
    test -e ${project.checks.linting}
    test -e ${project.checks.formatting}
    export HOME="$TMPDIR" XDG_CACHE_HOME="$TMPDIR/cache"
    cp -r ${src} work && chmod -R u+w work && cd work
    git init -q && git add .
    ${project.apps.coverage.program} --json | jq -e '
      (.files | INDEX(.path)) as $f |
      all($f["api[1].json"], $f["nested/messages.txt"];
          .format == [] and .gaps == [] and
          any(.project_checks[]; .name == "lint:generated-wire" and .kind == "freshness")) and
      all($f["sibling/api[1].json"], $f["api1.json"]; .format[0].name == "json" and .project_checks == []) and
      .unmapped_project_checks == []'

    touch -t 200001010101 'api[1].json'
    stamp=$(stat -c %Y 'api[1].json')
    (cd nested && ${project.apps.generate-wire.program})
    test "$stamp" = "$(stat -c %Y 'api[1].json')"
    test ! -e scratch-only

    printf '{"revision":2}\n' > schema.txt
    rm nested/messages.txt
    printf '{"ordinary":true}\n' > 'sibling/api[1].json'
    ${project.apps.format.program} --no-cache
    cmp 'sibling/api[1].json' '${src}/sibling/api[1].json'
    cmp 'api[1].json' '${src}/api[1].json'
    if ${project.apps.lint.program} > "$TMPDIR/diff" 2>&1; then exit 1; fi
    grep -F -- '-{"revision":1}' "$TMPDIR/diff"
    grep -F -- '+{"revision":2}' "$TMPDIR/diff"
    grep -F 'nested/messages.txt: missing' "$TMPDIR/diff"
    cmp 'api[1].json' '${src}/api[1].json'
    test ! -e nested/messages.txt

    for marker in omit fail; do
      touch "$marker"
      if ${project.apps.generate-wire.program}; then exit 1; fi
      cmp 'api[1].json' '${src}/api[1].json'
      test ! -e nested/messages.txt
      rm "$marker"
    done
    (cd nested && ${project.apps.generate-wire.program})
    cmp 'api[1].json' schema.txt
    cmp nested/messages.txt ${src}/nested/messages.txt
    ${project.apps.lint.program}

    mv nested "$TMPDIR/outside"
    ln -s "$TMPDIR/outside" nested
    printf 'leave alone\n' > "$TMPDIR/outside/messages.txt"
    if ${project.apps.generate-wire.program}; then exit 1; fi
    grep -Fx 'leave alone' "$TMPDIR/outside/messages.txt"
    touch "$out"
  ''
