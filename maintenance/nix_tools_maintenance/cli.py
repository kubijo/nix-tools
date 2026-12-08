"""Rich CLI for checkout maintenance, installed only in the development shell."""

import sys
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Annotated, Literal, cast

import tyro
from rich.console import Console
from rich.text import Text

from . import dev, release
from .process import Context, MaintenanceError


@dataclass
class Options:
    root: Path
    """Checkout to maintain."""
    command: Annotated[
        Literal[
            'format',
            'lint',
            'outdated',
            'check',
            'update',
            'shell',
            'test',
            'typecheck',
            'tracked',
            'lockcheck',
            'validate',
            'outputs',
            'test-list',
            'update-goldens',
            'clean',
            'release',
        ],
        tyro.conf.Positional,
    ]
    """Repository operation. Arguments after -- are passed to that operation unchanged."""


def main() -> int:
    arguments = sys.argv[1:]
    separator = arguments.index('--') if '--' in arguments else len(arguments)
    options = cast(Callable[..., Options], tyro.cli)(Options, args=arguments[:separator])
    extra = arguments[separator + 1 :]
    console = Console(highlight=False, markup=False)
    context = Context(options.root.resolve(), console)
    try:
        if options.command == 'release':
            if len(extra) != 1:
                raise MaintenanceError('release requires major, minor, or patch.')
            return release.run(context, release.parse_level(extra[0]))
        return dev.run(context, options.command, extra)
    except (MaintenanceError, OSError) as error:
        Console(stderr=True, highlight=False).print(Text(f'nix-tools-maint: {error}', style='red'), soft_wrap=True)
        return 1
    except KeyboardInterrupt:
        console.print('Cancelled.', style='yellow')
        return 130
