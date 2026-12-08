# Temporary release updates ahead of nixpkgs-unstable. Once nixpkgs catches up,
# use its package unchanged so a later lockfile update cannot downgrade a tool.
_final: prev:
let
  inherit (prev) lib;
  update =
    name: version: overrides:
    if lib.versionOlder prev.${name}.version version then
      prev.${name}.overrideAttrs (finalAttrs: old: { inherit version; } // overrides finalAttrs old)
    else
      prev.${name};
in
{
  # Same recipe as nixpkgs master; already available from cache.nixos.org.
  buf = update "buf" "1.76.0" (
    finalAttrs: old: {
      src = old.src.override {
        tag = "v${finalAttrs.version}";
        hash = "sha256-+Sg5Ae8jYKwP+h5vW39zlj5cNzjpjkIYamrMdwjhPao=";
      };
      vendorHash = "sha256-G9A+D7kCMGjxCRyN7gzYEGIcAehItq+57gd3nBLDSw0=";
    }
  );

  djlint = update "djlint" "1.54.5" (
    finalAttrs: old: {
      src = old.src.override {
        tag = "v${finalAttrs.version}";
        hash = "sha256-z47Kq4MMj1PyrVfNlF47nx7O3FE7wfOf8kaIOgH6sOA=";
      };
    }
  );

  phpstan = update "phpstan" "2.4.0" (
    finalAttrs: old: {
      src = old.src.override {
        tag = finalAttrs.version;
        hash = "sha256-MRISqcvv5/dG24lDMUd/9NiCsb68MFIACi40u8uwjaM=";
      };
      passthru = old.passthru // {
        turboSrc = old.passthru.turboSrc.override {
          tag = finalAttrs.version;
          hash = "sha256-/Y8C2fvUXkwiFTNgnVwKeoduJYgaLtAgn9E+eW8j+Qc=";
        };
      };
    }
  );

  sqlfluff = update "sqlfluff" "4.6.0" (
    finalAttrs: old: {
      src = old.src.override {
        tag = finalAttrs.version;
        hash = "sha256-bcqds4ztHF2eI3Bf+W7FHaP/raWMvfRFIkaKhzRKCQY=";
      };
      disabledTests = old.disabledTests ++ [
        # Matches nixpkgs master: this test overwrites PYTHONPATH, hiding Nix dependencies.
        "test_generator_imports_checkout_when_another_sqlfluff_is_on_path"
      ];
    }
  );
}
