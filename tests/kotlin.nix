{
  api,
  lib,
  system,
  toolPkgs,
}:
let
  inherit (builtins) throw tryEval;
  project =
    args:
    api.configure (
      {
        inherit system toolPkgs;
        src = ./fixtures/fmt/ktlint/out;
        treeRootFile = ".fixture-root";
        exclude = [ ".fixture-root" ];
      }
      // args
    );
  kotlinProject =
    configFile:
    project {
      jdk = toolPkgs.jdk25;
      format.kotlin = { inherit configFile; };
      lint.kotlin = { inherit configFile; };
    };
  two = kotlinProject ./fixtures/kotlin/.editorconfig;
  limited = kotlinProject (
    toolPkgs.writeText "editorconfig" ''
      root = true
      [*.kt]
      indent_size = 2
      max_line_length = 60
      ktlint_standard_max-line-length = enabled
    ''
  );
  wireProject =
    includeGenerated:
    project {
      generated.wire = {
        files = [ "gen[1]/Wire.kt" ];
        command = toolPkgs.writeShellScript "make-wire" ''
          printf 'val   wire=1\n' > 'gen[1]/Wire.kt'
        '';
      };
      lint.kotlin = {
        package = toolPkgs.ktlint;
      }
      // lib.optionalAttrs includeGenerated { inherit includeGenerated; };
    };
  reporting = project {
    jdk = toolPkgs.jdk25;
    lint.kotlin = {
      configFile = ./fixtures/kotlin/.editorconfig;
      extraOptions = [
        "--reporter=checkstyle,output=build/ktlint.xml"
        "--baseline"
        "build/baseline.xml"
      ];
    };
  };
  four = kotlinProject (
    toolPkgs.writeText "editorconfig" "root = true\n[*.{kt,kts}]\nindent_size = 4\n"
  );
  nested = kotlinProject (
    toolPkgs.writeText "editorconfig" "root = true\n[src/*.kt]\nindent_size = 2\n"
  );
  mobile = project {
    format.kotlin = {
      tool = "ktfmt";
      package = toolPkgs.ktfmt;
      extraOptions = [ "--kotlinlang-style" ];
    };
    lint.extraProjectCheckers.kotlin = {
      command = lib.getExe toolPkgs.detekt;
      options = [
        "--input"
        "."
        "--config"
        (toolPkgs.writeText "detekt.yml" ''
          style:
            ForbiddenImport:
              active: true
              imports:
                - value: 'java.util.Date'
                  reason: 'Use java.time types.'
        '')
      ];
    };
  };
  disabled = project {
    jdk = throw "a disabled Kotlin tool forced the JDK";
    format = {
      kotlin.enable = false;
      cpp.enable = false;
      csharp.enable = false;
    };
    lint.kotlin.enable = false;
  };
in
assert (tryEval disabled.apps.format.program).success;
assert (tryEval disabled.apps.lint.program).success;
assert !(tryEval (project { format.cpp = true; }).apps.format.program).success;
assert !(tryEval (project { format.csharp = true; }).apps.format.program).success;
assert !(tryEval (project { format.kotlin = true; }).apps.format.program).success;
assert !(tryEval (project { lint.kotlin = true; }).apps.lint.program).success;
toolPkgs.runCommandLocal "kotlin-consumer"
  {
    nativeBuildInputs = [
      toolPkgs.gitMinimal
      toolPkgs.jq
    ];
  }
  ''
    export HOME="$TMPDIR" XDG_CACHE_HOME="$TMPDIR/cache"
    mkdir work && cd work && touch .fixture-root
    cp ${./fixtures/fmt/ktlint/in}/* .
    chmod u+w *.kt *.kts
    printf 'root = true\n[*.{kt,kts}]\nindent_size = 3\n' > .editorconfig
    git init -q
    git add Counter.kt build.gradle.kts

    mkdir src
    ${nested.apps.format.program} --stdin src/Counter.kt < Counter.kt > "$TMPDIR/editor.kt"
    cmp "$TMPDIR/editor.kt" ${./fixtures/fmt/ktlint/out/Counter.kt}
    test ! -e src/Counter.kt

    mkdir build
    # ktlint can create a baseline on its first run and read it on the next.
    ${reporting.apps.lint.program} || test -s build/baseline.xml
    grep -F '<file name="Counter.kt">' build/ktlint.xml
    grep -F '<file name="Counter.kt">' build/baseline.xml
    ${reporting.apps.lint.program}
    if grep -F '<error ' build/ktlint.xml; then exit 1; fi

    ${two.apps.format.program}
    cmp Counter.kt ${./fixtures/fmt/ktlint/out/Counter.kt}
    cmp build.gradle.kts ${./fixtures/fmt/ktlint/out/build.gradle.kts}
    ${two.apps.lint.program}
    ${two.apps.coverage.program} --json | jq -e '
      [.files[] | select(.path == "Counter.kt" or .path == "build.gradle.kts")] |
      length == 2 and all(.[]; .format[0].name == "kotlin" and .lint == [{"name":"kotlin","kind":"syntax"}])'

    # Same files and warm cache. Only the declared policy changes.
    ${four.apps.format.program}
    cmp Counter.kt ${./fixtures/fmt/ktfmt/out/Counter.kt}
    ${four.apps.lint.program}
    if ${two.apps.lint.program}; then
      echo "two-space lint accepted four-space formatting" >&2
      exit 1
    fi

    ${mobile.apps.format.program} --ci
    ${mobile.apps.lint.program}
    printf 'import java.util.Date\n\nval today = Date()\n' > Today.kt
    if ${mobile.apps.lint.program} > report 2>&1; then
      echo "detekt accepted the forbidden import" >&2
      exit 1
    fi
    grep -F ForbiddenImport report

    mkdir ../partial && cd ../partial && touch .fixture-root
    cp ${./fixtures/fmt/ktlint/in/Counter.kt} Counter.kt
    chmod u+w Counter.kt
    printf 'class Stage {\nval aReallyReallyReallyReallyReallyReallyReallyReallyReallyLongPropertyNameThatCannotBeWrapped=1\n}\n' > Stage.kt
    if ${limited.apps.format.program} --no-cache Counter.kt Stage.kt > report 2>&1; then exit 1; fi
    grep -F 'max-line-length' report
    cmp Counter.kt ${./fixtures/fmt/ktlint/out/Counter.kt}
    grep -F '  val aReallyReallyReallyReallyReallyReallyReallyReallyReallyLongPropertyNameThatCannotBeWrapped =' Stage.kt

    mkdir ../generated && cd ../generated && touch .fixture-root && git init -q
    ${(wireProject false).apps.generate-wire.program}
    mkdir -p 'sub/gen[1]' && cp 'gen[1]/Wire.kt' 'sub/gen[1]/Wire.kt'
    git add .
    ${(wireProject false).apps.coverage.program} --json | jq -e '
      (.files | INDEX(.path)) as $f |
      ($f["gen[1]/Wire.kt"].lint == []) and
      ($f["gen[1]/Wire.kt"].project_checks | any(.kind == "freshness")) and
      ($f["sub/gen[1]/Wire.kt"].lint | any(.name == "kotlin"))'
    if ${(wireProject false).apps.lint.program} > report 2>&1; then exit 1; fi
    grep -F 'sub/gen[1]/Wire.kt' report
    printf 'val wire = 1\n' > 'sub/gen[1]/Wire.kt'
    ${(wireProject false).apps.lint.program}
    if ${(wireProject true).apps.lint.program} > report 2>&1; then exit 1; fi
    grep -F 'gen[1]/Wire.kt' report
    touch "$out"
  ''
