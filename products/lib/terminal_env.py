"""Literal CLI output with terminal capabilities and environment handling from Rich."""

from rich.console import Console


def output_console(*, stderr: bool = False, no_color: bool = False, plain: bool = False) -> Console:
    detected = Console(stderr=stderr, no_color=True if no_color else None, highlight=False, markup=False, emoji=False)
    if plain or detected.no_color:
        return Console(
            stderr=stderr,
            force_terminal=False if plain else None,
            color_system=None,
            highlight=False,
            markup=False,
            emoji=False,
        )
    return detected


def error(message: str) -> None:
    output_console(stderr=True).out(message, style='red')
