"""Normalize physical line endings in Java properties without changing value bytes."""

import getopt
import sys
from pathlib import Path


def normalize(content: bytes) -> bytes:
    if not content:
        return content
    # A final continuation can have different meanings at EOF, LF and CRLF in
    # java.util.Properties.load. Keep its original terminator, including no terminator.
    body = content.removesuffix(b'\n').removesuffix(b'\r')
    backslashes = len(body) - len(body.rstrip(b'\\'))
    ending = content[len(body) :] if backslashes % 2 else b'\n'
    return body.replace(b'\r\n', b'\n').replace(b'\r', b'\n') + ending


def main() -> None:
    _, files = getopt.getopt(sys.argv[1:], '')
    for filename in files:
        path = Path(filename)
        content = path.read_bytes()
        if b'\0' in content or content.startswith((b'\xff\xfe', b'\xfe\xff')):
            raise ValueError(f'{path}: expected an ASCII-compatible properties file')
        formatted = normalize(content)
        if formatted != content:
            _ = path.write_bytes(formatted)


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, getopt.GetoptError) as error:
        sys.exit(str(error))
