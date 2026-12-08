"""Package-manager providers keyed by their public configuration names."""

from . import cargo, composer, emacs, npm, pnpm, uv, yarn
from .contract import Provider

PROVIDERS: dict[str, Provider] = {
    'cargo': cargo.report,
    'composer': composer.report,
    'emacs': emacs.report,
    'npm': npm.report,
    'pnpm': pnpm.report,
    'uv': uv.report,
    'yarn': yarn.report,
}
