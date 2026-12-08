set working-directory := '../..'

import 'common.just'

# Cut a release: bump LEVEL (major|minor|patch), date the changelog, commit and tag. Does not push.
[no-exit-message]
tag level:
    @{{ maint }} release -- "$@"
