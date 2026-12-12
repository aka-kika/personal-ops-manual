#!/usr/bin/env python3
"""Checks the app's SVG icons for what Apple's SVG reader (asset catalogs) draws wrong.

Seen in 2.5.0: a <style> block is ignored (ChatGPT drew nothing), and arc flags written
squeezed together ("0 01-4.45" instead of "0 0 1 -4.45") are misread (Gemini drew as a
dot, Codex lost part of its cloud, Ollama its eyes). Run by build.sh and release.sh.

    scripts/check-icons.py          lists problems, exits 1 when there are any
    scripts/check-icons.py --fix    spells out the arc flags in place (shapes unchanged)
"""
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent / "OpsManual" / "Resources" / "Assets.xcassets"
NUM = re.compile(r'[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?')
ARGS = {'M': 2, 'L': 2, 'H': 1, 'V': 1, 'C': 6, 'S': 4, 'Q': 4, 'T': 2, 'A': 7, 'Z': 0}


def spelled(d):
    """The path data with every number and arc flag as its own token."""
    out, i, cmd = [], 0, None

    def skip():
        nonlocal i
        while i < len(d) and d[i] in ' ,\t\r\n':
            i += 1

    def num():
        nonlocal i
        skip()
        m = NUM.match(d, i)
        if m is None:
            raise ValueError(f"number expected at {d[i:i + 12]!r}")
        i = m.end()
        return m.group(0)

    def flag():
        nonlocal i
        skip()
        c = d[i] if i < len(d) else ''
        if c not in ('0', '1'):
            raise ValueError(f"arc flag expected at {d[i:i + 12]!r}")
        i += 1
        return c

    while True:
        skip()
        if i >= len(d):
            break
        if d[i].isalpha():
            if d[i].upper() not in ARGS:
                raise ValueError(f"unknown command {d[i]!r}")
            cmd = d[i]
            i += 1
            out.append(cmd)
            if cmd in 'Zz':
                continue
        if cmd is None:
            raise ValueError("path data does not start with a command")
        if cmd in 'Aa':
            out += [num(), num(), num(), flag(), flag(), num(), num()]
        else:
            out += [num() for _ in range(ARGS[cmd.upper()])]
        cmd = {'M': 'L', 'm': 'l'}.get(cmd, cmd)
    return ' '.join(out)


def squeezed(d):
    """True when a number or arc flag is not its own token ("01" read as one number)."""
    return spelled(d).split(' ') != re.findall(r'[A-Za-z]|' + NUM.pattern, d)


def main():
    fix = "--fix" in sys.argv
    problems = []
    for svg in sorted(ROOT.rglob("*.svg")):
        text = svg.read_text(encoding="utf-8")
        name = svg.relative_to(ROOT)
        if "<style" in text:
            problems.append(f"{name}: <style> block (put the colour on each shape)")
        if "<foreignObject" in text:
            problems.append(f"{name}: <foreignObject> is not drawn")
        # d="..." or d='...'
        paths = list(re.finditer(r'(\sd=)(["\'])(.*?)\2', text, re.S))
        bad, squeezed_any, new = False, False, text
        for m in reversed(paths):
            try:
                fixed = spelled(m.group(3))
            except (ValueError, IndexError, KeyError) as error:
                problems.append(f"{name}: path data cannot be read ({error})")
                bad = True
                continue
            if squeezed(m.group(3)):
                squeezed_any = True
                new = new[:m.start(3)] + fixed + new[m.end(3):]
        if squeezed_any and not bad:
            if fix:
                svg.write_text(new, encoding="utf-8")
                print(f"fixed {name}")
            else:
                problems.append(f"{name}: squeezed arc flags (scripts/check-icons.py --fix)")
    for p in problems:
        print(p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
