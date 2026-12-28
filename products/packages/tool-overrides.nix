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
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (
      pyFinal: pyPrev:
      # These plugin releases require flit_core <4 to build their wheels.
      lib.mapAttrs
        (
          name: version:
          let
            plugin = pyPrev.${name};
          in
          if
            plugin.version == version
            && lib.versionAtLeast pyPrev.flit-core.version "4"
            && lib.elem pyPrev.flit-core (plugin.build-system or [ ])
          then
            plugin.override { flit-core = pyFinal.flit-core_3; }
          else
            plugin
        )
        {
          mdformat-frontmatter = "2.0.10";
          mdformat-simple-breaks = "0.1.0";
        }
    )
  ];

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

  djlint = update "djlint" "1.54.9" (
    finalAttrs: old: {
      src = old.src.override {
        tag = "v${finalAttrs.version}";
        hash = "sha256-t8dPIuAYNiJTYWDj8x51edrU/1hWa79kClF3NcaJz6w=";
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
