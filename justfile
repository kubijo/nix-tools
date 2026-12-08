set working-directory := '.'

import 'maintenance/just/common.just'

# Development and tests: `just dev`.
mod dev 'maintenance/just/dev.just'

# Cutting a release: `just release`.
mod release 'maintenance/just/release.just'

# Run the development validation gate.
[no-exit-message]
validate:
    @just --justfile {{ quote(justfile()) }} dev::validate
