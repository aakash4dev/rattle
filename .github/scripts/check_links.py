# Copyright 2026 Anthropic PBC
# SPDX-License-Identifier: Apache-2.0

"""Checks that every relative link in the repository's Markdown files points at a file or folder that exists.

Usage: python3 check_links.py ROOT. Prints each broken link and exits with 1 if there is any.
"""

import os
import re
import sys

LINK = re.compile(r"\]\(([^)#\s]+)(?:#[^)\s]*)?\)")
SKIP_DIRS = {".git", "node_modules", "target", "build"}


def main(root):
    broken = []
    for folder, dirs, files in os.walk(root):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for file in files:
            if not file.endswith(".md"):
                continue
            path = os.path.join(folder, file)
            with open(path, encoding="utf-8", errors="replace") as f:
                text = f.read()
            # Links inside fenced code blocks are examples, not links.
            text = re.sub(r"```.*?```", "", text, flags=re.S)
            for match in LINK.finditer(text):
                target = match.group(1)
                if re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*:", target) or target.startswith("<"):
                    continue
                if not os.path.exists(os.path.normpath(os.path.join(folder, target))):
                    broken.append(f"{os.path.relpath(path, root)}: {target}")
    for line in broken:
        print(line)
    print(f"{len(broken)} broken links", file=sys.stderr)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "."))
