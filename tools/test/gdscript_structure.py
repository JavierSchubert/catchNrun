"""Structural checks for GDScript source, offline (no Godot).

This is NOT a GDScript parser and does not pretend to be one. It works at the level a
tokenizer can be trusted: it tracks string literals, comments and bracket depth, and from
those derives the things that make a file fail to parse at all —

  * an unbalanced (, [ or { ,
  * an unterminated string,
  * a block header (func / if / for / while / match / else ...) that does not end in ':',
  * an indented block that no header opened,
  * indentation that mixes tabs and spaces.

It deliberately knows nothing about types, names or the engine API. Its value comes from
being calibrated against the whole repository: every existing file parses in Godot today, so
a report on one of them means the checker is wrong, not the code (see test_gdscript_structure).

    from gdscript_structure import check_file
    problems = check_file(Path("src/sandbox/training_dummy.gd"))
"""

from __future__ import annotations

import re
from pathlib import Path

OPENERS = {"(": ")", "[": "]", "{": "}"}
CLOSERS = {")": "(", "]": "[", "}": "{"}


def _strip_code(line: str, in_block_string: str | None) -> tuple[str, str | None]:
    """Return the line with strings blanked and the comment removed.

    `in_block_string` carries a triple-quote delimiter across lines. Blanking rather than
    deleting keeps column numbers intact and keeps brackets inside strings from counting.
    """
    out: list[str] = []
    index = 0
    length = len(line)
    if in_block_string:
        end = line.find(in_block_string)
        if end == -1:
            return "", in_block_string
        out.append(" " * (end + len(in_block_string)))
        index = end + len(in_block_string)
        in_block_string = None

    while index < length:
        char = line[index]
        if char == "#":
            break
        if char in "\"'":
            triple = line[index : index + 3]
            if triple in ('"""', "'''"):
                end = line.find(triple, index + 3)
                if end == -1:
                    out.append(" " * (length - index))
                    return "".join(out), triple
                out.append(" " * (end + 3 - index))
                index = end + 3
                continue
            quote = char
            cursor = index + 1
            while cursor < length:
                if line[cursor] == "\\":
                    cursor += 2
                    continue
                if line[cursor] == quote:
                    break
                cursor += 1
            if cursor >= length:
                # Unterminated string: report it by leaving the quote in place.
                out.append(line[index:])
                return "".join(out), None
            out.append(" " * (cursor + 1 - index))
            index = cursor + 1
            continue
        out.append(char)
        index += 1
    return "".join(out), in_block_string


def _indent_width(line: str) -> int:
    return len(line) - len(line.lstrip("\t"))


def check_file(path: Path) -> list[str]:
    """Structural problems in `path`, each as 'line N: message'. Empty = structurally sound."""
    problems: list[str] = []
    text = path.read_text(encoding="utf-8")
    depth_stack: list[tuple[str, int]] = []
    in_block_string: str | None = None
    indent_stack = [0]
    expect_indent = False
    continuation = False
    header_line = 0

    for number, raw in enumerate(text.splitlines(), start=1):
        was_in_string = in_block_string
        code, in_block_string = _strip_code(raw, in_block_string)
        stripped = code.strip()

        if not was_in_string and not continuation and not depth_stack:
            leading = raw[: len(raw) - len(raw.lstrip(" \t"))]
            if " " in leading and stripped:
                problems.append(f"line {number}: indentation mixes spaces and tabs")
            if stripped:
                indent = _indent_width(raw)
                if expect_indent:
                    if indent <= indent_stack[-1]:
                        problems.append(
                            f"line {number}: expected an indented block after line {header_line}"
                        )
                    else:
                        indent_stack.append(indent)
                    expect_indent = False
                else:
                    while len(indent_stack) > 1 and indent < indent_stack[-1]:
                        indent_stack.pop()
                    if indent > indent_stack[-1]:
                        problems.append(
                            f"line {number}: indented block that no statement opened"
                        )
                        indent_stack.append(indent)

        for column, char in enumerate(code, start=1):
            if char in OPENERS:
                depth_stack.append((char, number))
            elif char in CLOSERS:
                if not depth_stack:
                    problems.append(f"line {number}: '{char}' at column {column} closes nothing")
                elif depth_stack[-1][0] != CLOSERS[char]:
                    opener, opened_at = depth_stack[-1]
                    problems.append(
                        f"line {number}: '{char}' closes '{opener}' opened on line {opened_at}"
                    )
                    depth_stack.pop()
                else:
                    depth_stack.pop()

        if in_block_string or depth_stack:
            continuation = True
            continue
        continuation = stripped.endswith("\\")
        if continuation or not stripped:
            continue

        # The real GDScript rule, and the only one worth encoding: a logical line that ends
        # in ':' opens an indented block. That covers func, if/else, for, while, class — and
        # equally match arms and multi-line lambdas, which no keyword list would have caught.
        # (`enum X { A, B }` needs no colon, and `if x: return` is a complete statement.)
        logical = stripped.rstrip("\\").strip()
        if logical.endswith(":"):
            expect_indent = True
            header_line = number
        elif logical.startswith("func ") or logical.startswith("static func "):
            problems.append(f"line {number}: function declaration does not end in ':'")

    for opener, opened_at in depth_stack:
        problems.append(f"line {opened_at}: '{opener}' is never closed")
    if in_block_string:
        problems.append(f"unterminated {in_block_string} string at end of file")
    return problems


def gd_files(root: Path) -> list[Path]:
    return sorted(
        p for p in root.rglob("*.gd") if ".godot" not in p.parts and "build" not in p.parts
    )
