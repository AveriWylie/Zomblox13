"""Record each migration's sha256 in its manifest.

Called by rebuild.sh --record. It exists as a separate file because rewriting a
Luau table from a shell one-liner is the kind of thing that works until a path
has a space in it, and this repository's own path has several.
"""

import hashlib
import pathlib
import re
import sys

manifest = pathlib.Path(sys.argv[1])
folder = manifest.parent
text = manifest.read_text()


def digest(name: str) -> str:
    return hashlib.sha256((folder / f"{name}.luau").read_bytes()).hexdigest()


def fix(match: re.Match) -> str:
    name = match.group("file")
    return f'{match.group("head")}sha256 = "{digest(name)}"'


pattern = re.compile(
    r'(?P<head>file = "(?P<file>[^"]+)".*?)sha256 = "[^"]*"',
    re.DOTALL,
)
manifest.write_text(pattern.sub(fix, text))
