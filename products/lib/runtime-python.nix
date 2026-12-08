# The pinned tool set supplies the uv2nix environment. Explicit custom toolPkgs
# retain control of their Python packages, just as they do of other tools.
toolPkgs: toolPkgs.nix-tools-python or (toolPkgs.python3.withPackages (ps: [ ps.rich ]))
