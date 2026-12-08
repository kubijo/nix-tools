{
  fetchFromGitHub,
  stdenv,
  guile,
  coreutils,
  makeWrapper,
  lib,
}:
stdenv.mkDerivation (final: {
  pname = "sift-lisp";
  version = "1.45.1";
  src = fetchFromGitHub {
    owner = "jjba23";
    repo = "sift";
    rev = "v${final.version}";
    hash = "sha256-d6weshOUeK9ijNhvv+Y4dA4RWX7cfdmVmgmMM8qAPOI=";
  };
  nativeBuildInputs = [
    guile
    makeWrapper
  ];
  strictDeps = true;
  dontBuild = true;
  GUILE_AUTO_COMPILE = "0";
  doCheck = true;
  checkPhase = ''
    runHook preCheck
    ./bin/sift version
    ./bin/sift check src/sift/records.scm
    runHook postCheck
  '';
  installPhase = ''
    runHook preInstall
    site="$out/share/guile/site/3.0"
    install -d "$site" "$out/bin"
    cp -r src/sift "$site/"
    install -m755 bin/sift "$out/bin/sift"
    substituteInPlace "$out/bin/sift" \
      --replace-fail '$here/../src' "$site" \
      --replace-fail 'exec guile' "exec ${guile}/bin/guile -C $out/lib/guile/3.0/site-ccache" \
      --replace-fail '(begin (use-modules (sift cli))' \
        '(begin (use-modules (sift cli)) (fluid-set! %default-port-encoding "UTF-8") (for-each (lambda (port) (set-port-encoding! port "UTF-8")) (list (current-input-port) (current-output-port) (current-error-port)))'
    while IFS= read -r source; do
      target="$out/lib/guile/3.0/site-ccache/''${source#"$site/"}"
      mkdir -p "$(dirname "''${target%.scm}.go")"
      guild compile -L "$site" -o "''${target%.scm}.go" "$source"
    done < <(find "$site" -name '*.scm' | sort)
    runHook postInstall
  '';
  postFixup = ''
    wrapProgram "$out/bin/sift" \
      --prefix PATH : ${lib.makeBinPath [ coreutils ]} \
      --unset SIFT_LOAD_PATH --unset GUILE_LOAD_PATH --unset GUILE_LOAD_COMPILED_PATH
  '';
  meta = {
    description = "Formatter and linter for Scheme, Racket, Emacs Lisp and Common Lisp";
    homepage = "https://github.com/jjba23/sift";
    license = lib.licenses.mit;
    mainProgram = "sift";
    platforms = lib.platforms.unix;
  };
})
