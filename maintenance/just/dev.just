set working-directory := '../..'

import 'common.just'

# Format the tree in place.
format *args:
    @{{ maint }} format -- "$@"

# Lint the tree. Quiet unless something fails.
lint *args:
    @{{ maint }} lint -- "$@"

# Type-check Python helpers and tests.
[no-exit-message]
typecheck:
    @{{ maint }} typecheck

# Check Python lock consistency offline.
[no-exit-message]
lockcheck:
    @{{ maint }} lockcheck

# Audit dependencies; deliberately separate from cached checks.
outdated *args:
    @{{ maint }} outdated -- "$@"

# Run flake checks; pass -L for full build logs.
[no-exit-message]
check *args:
    @{{ maint }} check -- "$@"

# Every check this repo has, by name.
test-list:
    @{{ maint }} test-list

# One check, by the name `just dev test-list` prints.
test name:
    @{{ maint }} test -- "$@"

# Regenerate every golden. Review the diff.
update-goldens:
    @{{ maint }} update-goldens

# Evaluate every supported system's outputs.
outputs:
    @{{ maint }} outputs

# Fail if a fixture is gitignored and absent from the flake source.
tracked:
    @{{ maint }} tracked

# Run local checks, then flake checks.
[no-exit-message]
validate:
    @{{ maint }} validate

# Bump the pinned tool set. Formatter output moves with it, so this is a release.
update:
    @nix flake update --flake {{ quote(flake_dir) }}

# Enter the dev shell.
shell:
    @nix develop {{ quote(flake_dir) }}

# Remove build products and tool scratch.
clean:
    @{{ maint }} clean
