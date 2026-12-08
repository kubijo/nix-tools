# This file's own location, so it holds when a submodule recipe runs elsewhere.
flake_dir := parent_directory(parent_directory(source_directory()))

set positional-arguments

# `module_file()` selects the importing justfile, including when invoked directly.
[default]
[private]
default:
    @just --justfile {{ quote(module_file()) }} --list --list-submodules

# Empty inside the dev shell. A PATH test would silently prefer a host toolchain.
nix_dev := if env("IN_NIX_SHELL", "") == "" { "nix develop " + quote(flake_dir) + " --option warn-dirty false --command" } else { "" }
maint := nix_dev + " nix-tools-maint " + quote(flake_dir)
