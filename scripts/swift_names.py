"""The Swift declaration scanner of the metric report: the names and line spans of the functions of a Swift file.

`functions_of(source)` returns a `Function` for each function and initializer with a body, with its Swift name in
documentation form, such as `Chart.path(in:)`, as the swift-ios profile names it in `Where`.
"""

import bisect
import re
from dataclasses import dataclass

TYPE_KEYWORDS = {"struct", "class", "enum", "actor", "extension", "protocol"}
OTHER_KEYWORDS = {"var", "let", "subscript", "deinit"}
MODIFIERS = {
    "public", "private", "fileprivate", "internal", "open", "package", "static", "class", "final",
    "override", "mutating", "nonmutating", "convenience", "required", "lazy", "weak", "unowned",
    "nonisolated", "isolated", "dynamic", "optional", "indirect", "prefix", "postfix", "infix",
    "consuming", "borrowing", "distributed",
}  # fmt: skip
# After `class`, one of these makes `class` a modifier, as in `class func`, not a class declaration.
CLASS_MEMBERS = MODIFIERS | OTHER_KEYWORDS | {"func", "init"}
TOKEN = re.compile(
    r"""(?P<word>@?[A-Za-z_][A-Za-z0-9_]*|`[^`\n]+`|\#[A-Za-z_][A-Za-z0-9_]*)
      |(?P<arrow>->)
      |(?P<op>[-+*/%!&|^~?.<>=]+)
      |(?P<punct>[{}()\[\],:;])""",
    re.VERBOSE,
)


@dataclass
class Function:
    """A function or initializer with a body: its name, its first line, its keyword line, and its last line.

    `start` is the line of its first attribute or modifier, so a tool line between `start` and `line` names
    it. `name` is its Swift name with each enclosing type and function, such as `Chart.path(in:)`.
    """

    name: str
    start: int
    line: int
    end: int = 0
    complexity: int = 1
    crap: float | None = None


@dataclass
class Token:
    text: str
    line: int


@dataclass
class Frame:
    """An open brace: a type or function body, or another block such as a closure."""

    kind: str
    name: str | None = None
    function: Function | None = None


def mask(source):
    """Return source with the text of comments and string literals replaced by spaces.

    The result has the same length and the same lines. String interpolations stay code.
    """
    out = list(source)
    blank = lambda a, b: out.__setitem__(slice(a, b), [c if c == "\n" else " " for c in source[a:b]])  # noqa: E731
    # Each entry: ["code", open parentheses or None at the top] or ["string", hashes, multi-line].
    stack = [["code", None]]
    i, n = 0, len(source)
    while i < n:
        mode = stack[-1]
        if mode[0] == "code":
            i = mask_code(source, i, mode, stack, blank)
        else:
            i = mask_string(source, i, mode, stack, blank)
    return "".join(out)


def mask_code(source, i, mode, stack, blank):
    """Mask one comment, open one string, or step over one character of code. Return the next index."""
    if source.startswith("//", i):
        end = source.find("\n", i)
        end = len(source) if end < 0 else end
        blank(i, end)
        return end
    if source.startswith("/*", i):
        depth, j = 1, i + 2
        while j < len(source) and depth:
            if source.startswith("/*", j):
                depth, j = depth + 1, j + 2
            elif source.startswith("*/", j):
                depth, j = depth - 1, j + 2
            else:
                j += 1
        blank(i, j)
        return j
    if quote := re.match(r'(#*)("""|")', source[i : i + 64]):
        stack.append(["string", len(quote[1]), quote[2] == '"""'])
        return i + quote.end()
    if mode[1] is not None:
        if source[i] == "(":
            mode[1] += 1
        elif source[i] == ")":
            if mode[1] == 0:
                stack.pop()
            else:
                mode[1] -= 1
    return i + 1


def mask_string(source, i, mode, stack, blank):
    """Mask one character or escape of a string, or close it, or open an interpolation."""
    hashes, multi_line = mode[1], mode[2]
    close = ('"""' if multi_line else '"') + "#" * hashes
    if source.startswith(close, i):
        stack.pop()
        return i + len(close)
    escape = "\\" + "#" * hashes
    if source.startswith(escape + "(", i):
        stack.append(["code", 0])
        return i + len(escape) + 1
    if source.startswith(escape, i):
        blank(i, i + len(escape) + 1)
        return i + len(escape) + 1
    blank(i, i + 1)
    return i + 1


def tokens(source):
    masked = mask(source)
    newlines = [i for i, c in enumerate(masked) if c == "\n"]
    found = []
    for match in TOKEN.finditer(masked):
        found.append(Token(match.group().strip("`"), bisect.bisect_left(newlines, match.start()) + 1))
    return found


def matching(toks, k, opening, closing):
    """Return the index of the token that closes the bracket at toks[k]."""
    depth = 0
    for j in range(k, len(toks)):
        depth += toks[j].text == opening
        depth -= toks[j].text == closing
        if depth == 0:
            return j
    return len(toks) - 1


def skip_generics(toks, k):
    """Return the index after a generic parameter clause `<...>` at toks[k], or k when there is none."""
    if k >= len(toks) or not toks[k].text.startswith("<"):
        return k
    depth = 0
    for j in range(k, len(toks)):
        if toks[j].text != "->":
            depth += toks[j].text.count("<") - toks[j].text.count(">")
        if depth <= 0:
            return j + 1
    return len(toks)


def labels(toks, k):
    """Return the argument labels of the parameter clause that opens at toks[k], such as `_:quantity:`."""
    if k >= len(toks) or toks[k].text != "(":
        return ""
    end = matching(toks, k, "(", ")")
    found, piece, depth = [], [], 0
    for tok in toks[k + 1 : end] + [Token(",", 0)]:
        if tok.text in ("(", "[", "{"):
            depth += 1
        elif tok.text in (")", "]", "}"):
            depth -= 1
        if depth == 0 and tok.text == ",":
            names = [part.text for part in piece[: next((j for j, p in enumerate(piece) if p.text == ":"), 0)]]
            # A piece without a colon, such as `B>` of `Dictionary<A, B>`, continues the parameter before.
            if names:
                found.append(names[0] + ":")
            piece = []
        else:
            piece.append(tok)
    return "".join(found)


def head_start(toks, k):
    """Return the line of the first attribute or modifier before the declaration keyword at toks[k]."""
    j = k - 1
    while j >= 0:
        text = toks[j].text
        if text == ")":
            depth = 0
            while j >= 0:
                depth += (toks[j].text == ")") - (toks[j].text == "(")
                if depth == 0:
                    break
                j -= 1
            j -= 1
            continue
        if text in MODIFIERS or text.startswith("@"):
            j -= 1
            continue
        break
    return toks[j + 1].line


def declaration(toks, k):
    """Return (kind, name) for a declaration keyword at toks[k], or None when it is no declaration."""
    text = toks[k].text
    after = toks[k + 1].text if k + 1 < len(toks) else ""
    if text in TYPE_KEYWORDS:
        if text == "class" and (after in CLASS_MEMBERS or not re.match(r"[A-Za-z_]", after)):
            return None
        if text == "extension":
            parts, j = [after], k + 2
            while j + 1 < len(toks) and toks[j].text == "." and re.match(r"[A-Za-z_]", toks[j + 1].text):
                parts.append(toks[j + 1].text)
                j += 2
            return "type", ".".join(parts)
        return "type", after
    if text == "func" and after:
        found = labels(toks, skip_generics(toks, k + 2))
        # An operator has no argument labels.
        if not re.match(r"[A-Za-z_]", after):
            found = "_:" * found.count(":")
        return "func", f"{after}({found})"
    if text == "init" and (k == 0 or toks[k - 1].text != "."):
        j = k + 1 + (after in ("?", "!"))
        return "func", f"init({labels(toks, skip_generics(toks, j))})"
    if text in OTHER_KEYWORDS:
        return "other", None
    return None


def functions_of(source):
    """Return each function and initializer with a body in source, in the order of their lines."""
    toks = tokens(source)
    frames, found, pending, parens = [], [], None, 0
    for k, tok in enumerate(toks):
        if tok.text in ("(", "["):
            parens += 1
        elif tok.text in (")", "]"):
            parens -= 1
        elif tok.text == "{":
            if pending is not None and pending[0] == parens:
                frames.append(pending[2])
                pending = None
            else:
                frames.append(Frame("other"))
        elif tok.text == "}":
            frame = frames.pop() if frames else Frame("other")
            if frame.function is not None:
                frame.function.end = tok.line
                found.append(frame.function)
            # The scope of a declaration without a body ends: a protocol requirement, for example.
            if pending is not None and len(frames) < pending[1]:
                pending = None
        elif decl := declaration(toks, k):
            kind, name = decl
            frame = Frame(kind, name)
            if kind == "func":
                outer = [f.name for f in frames if f.kind in ("type", "func")]
                frame.function = Function(".".join([*outer, name]), head_start(toks, k), tok.line)
            pending = (parens, len(frames), frame)
    return sorted(found, key=lambda f: f.line)
