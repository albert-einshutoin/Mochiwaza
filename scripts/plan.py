"""Only clean modifications to existing design notes may select docs alone."""
import os
from pathlib import Path
import re
import subprocess

NOTES = {b'docs/design.md', b'docs/references.md', b'docs/roadmap.md'}


def select(raw):
    parts = raw.split(b'\0')
    if len(parts) < 3 or len(parts) % 2 != 1 or parts[-1]:
        return 'ci'
    for status, name in zip(parts[:-1:2], parts[1::2], strict=True):
        if status != b'M' or name not in NOTES:
            return 'ci'
        path = Path(name.decode())
        if not path.is_file() or path.is_symlink():
            return 'ci'
    return 'ci-docs'


def plan(base):
    if not re.fullmatch('[0-9a-f]{40}', base):
        return 'ci'
    try:
        if subprocess.check_output(['git', 'status', '--porcelain=v1', '-z', '--untracked-files=all']):
            return 'ci'
        raw = subprocess.check_output(['git', 'diff', '--no-ext-diff', '--no-textconv',
                                       '--no-renames', '--name-status', '-z', base+'...HEAD', '--'])
        return select(raw)
    except (subprocess.CalledProcessError, OSError):
        return 'ci'


if __name__ == '__main__':
    print(plan(os.environ.get('BASE_SHA', '')))
