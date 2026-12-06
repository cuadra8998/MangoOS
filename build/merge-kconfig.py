#!/usr/bin/env python3
"""Merge KDE config files: every key in each SOURCE is set in DEST (the
source wins), keeping DEST's other groups, keys and comments.

Usage: merge-kconfig.py DEST SOURCE [SOURCE...]
"""
import pathlib
import sys


def parse(text: str) -> list[tuple[str, list[str]]]:
    """[(group header or "", [lines])] in file order."""
    groups: list[tuple[str, list[str]]] = [("", [])]
    for line in text.splitlines():
        if line.startswith("[") and line.rstrip().endswith("]"):
            groups.append((line.rstrip(), []))
        else:
            groups[-1][1].append(line)
    return groups


def key_of(line: str) -> str | None:
    stripped = line.strip()
    if not stripped or stripped.startswith("#") or "=" not in stripped:
        return None
    return stripped.split("=", 1)[0].strip()


def merge(dest_text: str, source_text: str) -> str:
    dest = parse(dest_text)
    index = {header: lines for header, lines in dest}
    for header, lines in parse(source_text):
        if not header:
            continue   # comments before the first group stay in the source
        entries = [line for line in lines if key_of(line)]
        if not entries:
            continue
        if header not in index:
            index[header] = []
            dest.append((header, index[header]))
        target = index[header]
        for line in entries:
            key = key_of(line)
            for i, existing in enumerate(target):
                if key_of(existing) == key:
                    target[i] = line
                    break
            else:
                # Before trailing blank lines, so groups stay separated.
                at = len(target)
                while at > 0 and not target[at - 1].strip():
                    at -= 1
                target.insert(at, line)
    out = []
    for header, lines in dest:
        if header:
            if out and out[-1].strip():
                out.append("")
            out.append(header)
        out.extend(lines)
    return "\n".join(out).strip("\n") + "\n"


def main() -> int:
    dest = pathlib.Path(sys.argv[1])
    text = dest.read_text() if dest.is_file() else ""
    for source in sys.argv[2:]:
        text = merge(text, pathlib.Path(source).read_text())
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
