{
  lib,
  toolPkgs,
  jdk,
  generatedFiles ? [ ],
}:
phase: value:
let
  inherit (builtins)
    getContext
    length
    map
    removeAttrs
    throw
    toString
    ;
  inherit (import ./options.nix { inherit lib; })
    fileCheckerOptions
    formatterOptions
    resolveIncludes
    toggle
    toTreefmtExcludes
    ;
  formatting = phase == "format";
  raw = if lib.isBool value then { enable = value; } else value;
  tool = raw.tool or "ktlint";
  opts =
    if formatting then
      toggle formatterOptions (removeAttrs raw [ "tool" ])
    else
      toggle fileCheckerOptions (removeAttrs raw [ "includeGenerated" ]);
  includeGenerated = raw.includeGenerated or false;
  exe =
    if opts.exe != null then
      opts.exe
    else
      lib.getExe' (
        if opts.package != null then
          opts.package
        else if jdk != null then
          toolPkgs.${tool}.override { jre_headless = jdk; }
        else
          throw "${phase}.kotlin needs a Java runtime. Supply top-level jdk, ${phase}.kotlin.package or ${phase}.kotlin.exe."
      ) tool;
  defaults = lib.optional (formatting && tool == "ktlint") "--format";
  args = (if (opts.options or null) != null then opts.options else defaults) ++ opts.extraOptions;
  policy = if opts.configFile == null then "-" else "${opts.configFile}";
  ktlintArgs = mode: [
    "${toolPkgs.python3}/bin/python3"
    "-I"
    "${./ktlint.py}"
    mode
    exe
    policy
    (toString (length args))
  ];
in
lib.optionalAttrs opts.enable {
  kotlin =
    assert lib.assertMsg (
      formatting || lib.isBool includeGenerated
    ) "lint.kotlin.includeGenerated must be a boolean";
    assert lib.assertMsg (lib.elem tool [
      "ktlint"
      "ktfmt"
    ]) "format.kotlin.tool must be ktlint or ktfmt";
    assert lib.assertMsg (
      opts.configFile == null || (tool == "ktlint" && getContext policy != { })
    ) "${phase}.kotlin.configFile requires ktlint and a Nix path or derivation output";
    {
      # treefmt hashes options, so tool, adapter and policy all belong in argv.
      command = toolPkgs.writeShellScript "kotlin-runner" ''exec "$@"'';
      options = (if tool == "ktlint" then ktlintArgs phase else [ exe ]) ++ args;
      includes = resolveIncludes opts [
        "*.kt"
        "*.kts"
      ];
    }
    // lib.optionalAttrs (formatting && tool == "ktlint") {
      stdin-options = ktlintArgs "stdin" ++ args ++ [ "$path" ];
    }
    // (
      if formatting then
        {
          excludes = toTreefmtExcludes opts.exclude;
          priority = if opts.priority != null then opts.priority else 0;
        }
      else
        {
          name = "kotlin";
          # fd interprets exclusions as gitignore globs. Anchor each escaped
          # output at the root so handwritten files of the same name still run.
          excludes =
            opts.exclude
            ++ lib.optionals (!includeGenerated) (
              map (file: "/" + lib.escape (lib.stringToCharacters "\\*?[]{}, ") file) generatedFiles
            );
          searchPaths = [ "." ];
          batch = if opts.batch != null then opts.batch else true;
          inherit (opts) stdin;
        }
    );
}
