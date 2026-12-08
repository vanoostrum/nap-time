"""Print Nap Time's metric report, as **Metric report** in craft:rules and the swift-ios profile say.

Usage, from any folder of a checkout:

- `python3 scripts/metric_report.py` prints the PR form against the merge base of `origin/main` and the
  working tree. `--base <ref>` takes another ref.
- `python3 scripts/metric_report.py --codebase` prints the codebase form of the whole repo.
- `--branch <name>` names the branch of the head for the iOS coverage. The default is the current branch.

It measures the tracked `*.swift` files under a `Stacks` path of `.claude/craft.md`: `complexity` with
SwiftLint, `crap` with SwiftLint and line coverage: of `swift test` for the files under
`Packages/<name>/Sources/`, and of the `Screenshots` job's `coverage.json` for the other files, which the
script reads from the branches `coverage` and `screenshots/<branch>` (ADR 0012), `duplication` with jscpd,
and `file length` as the line count. `crap` and `duplication` skip the test targets. The base runs in a
temporary git worktree. The script finds Swift and SwiftLint itself, from the versions in `.swift-version`
and `.swiftlint-version` of its own checkout. A tool that cannot run gives a `Not measured:` line, and the
script still exits 0.
"""

import argparse
import bisect
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tempfile
from contextlib import contextmanager
from dataclasses import dataclass, field
from pathlib import Path

import ios_coverage

CHECKOUT = Path(__file__).resolve().parent.parent
JSCPD_VERSION = "5.4.3"
MIN_TOKENS = "50"
NEW = "—"
METRICS = ("complexity", "crap", "duplication", "file length")
SKIPPED_EVERYWHERE = (".build", "DerivedData")
SWIFTLINT_CONFIG = "only_rules: [cyclomatic_complexity]\ncyclomatic_complexity: {warning: 1}\n"
COMPLEXITY_MESSAGE = re.compile(r"currently complexity is (\d+)")
HUNK = re.compile(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")
STACKS_PAIR = re.compile(r"`(.+?)` → `(.+?)`")
PROFILE = "swift-ios"


# The Swift declaration scanner.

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


# Tools.


@dataclass
class Tools:
    """The environment for the tools, and the version of each one, or None when it cannot run."""

    env: dict
    swiftlint: str | None
    swiftlint_version: str | None
    swift_version: str | None
    jscpd_error: str | None


def version_file(name):
    path = CHECKOUT / name
    return path.read_text().strip() if path.is_file() else ""


def tool_env():
    """Return the environment for the tools: the Swift of .swift-version first on PATH, on Linux."""
    env = dict(os.environ)
    swift_bin = Path.home() / ".local/share/swift" / version_file(".swift-version") / "usr/bin"
    if platform.system() == "Linux" and swift_bin.is_dir():
        env["PATH"] = f"{swift_bin}{os.pathsep}{env.get('PATH', '')}"
    return env


def first_line(cmd, env):
    """Return the first line of the output of cmd, or None when it cannot run."""
    try:
        result = subprocess.run(cmd, env=env, capture_output=True, text=True, check=True, timeout=600)
    except (OSError, subprocess.SubprocessError):
        return None
    lines = (result.stdout or result.stderr).strip().splitlines()
    return lines[0] if lines else ""


def find_tools():
    env = tool_env()
    installed = Path.home() / ".local/share/swiftlint" / version_file(".swiftlint-version") / "swiftlint"
    swiftlint = str(installed) if installed.is_file() else shutil.which("swiftlint", path=env["PATH"])
    swiftlint_version = first_line([swiftlint, "version"], env) if swiftlint else None
    swift = first_line(["swift", "--version"], env)
    swift_version = re.search(r"Swift version (\S+)", swift or "")
    jscpd = "npx not found"
    if shutil.which("npx", path=env["PATH"]):
        out = first_line(["npx", "--yes", f"jscpd@{JSCPD_VERSION}", "--version"], env)
        jscpd = None if out is not None else f"jscpd {JSCPD_VERSION} could not run"
    return Tools(
        env,
        swiftlint if swiftlint_version else None,
        swiftlint_version,
        swift_version[1] if swift_version else None,
        jscpd,
    )


def tools_line(found):
    parts = []
    if found.swiftlint:
        parts.append(f"complexity: SwiftLint {found.swiftlint_version}")
        if found.swift_version:
            parts.append(
                f"crap: swift test coverage (Swift {found.swift_version}), Screenshots coverage.json, "
                f"and SwiftLint {found.swiftlint_version}"
            )
    if found.jscpd_error is None:
        parts.append(f"duplication: jscpd {JSCPD_VERSION}")
    parts.append("file length: line count")
    return "Tools: " + ", ".join(parts)


def tool_gaps(found):
    """Return the reason that each metric cannot be measured, by metric."""
    gaps = {}
    if not found.swiftlint:
        reason = f"SwiftLint {version_file('.swiftlint-version')} not installed (run scripts/install-swiftlint.sh)"
        gaps["complexity"] = gaps["crap"] = reason
    elif not found.swift_version:
        gaps["crap"] = "swift not found"
    if found.jscpd_error is not None:
        gaps["duplication"] = found.jscpd_error
    return gaps


# Files and git.


def git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout


def stack_paths(root):
    """Return the paths that `Stacks` in .claude/craft.md maps to the swift-ios profile."""
    config = root / ".claude" / "craft.md"
    text = config.read_text(encoding="utf-8") if config.is_file() else ""
    row = next((line for line in text.splitlines() if line.startswith("| Stacks |")), "")
    pairs = STACKS_PAIR.findall(row)
    return tuple("" if path == "/" else path for path, profile in pairs if profile == PROFILE)


def is_test(path):
    """A file of a test target: a folder named `Tests`, `UITests`, or `<name>Tests`."""
    return any(part.endswith("Tests") for part in path.split("/")[:-1])


def is_measured(path, paths):
    parts = path.split("/")[:-1]
    skipped = any(part in SKIPPED_EVERYWHERE or part.endswith(".xcodeproj") for part in parts)
    return path.endswith(".swift") and path.startswith(paths) and not skipped and bool(paths)


def is_ios(path, paths):
    """A measured file of App, Store, or Widget: outside Packages/ and not in a test target."""
    return is_measured(path, paths) and not path.startswith("Packages/") and not is_test(path)


def is_package_source(path):
    parts = path.split("/")
    return len(parts) > 3 and parts[0] == "Packages" and parts[2] == "Sources" and not is_test(path)


def swift_files(root, paths):
    names = git(root, "ls-files", "-z", "--", "*.swift").split("\0")
    return sorted(name for name in names if name and is_measured(name, paths) and (root / name).is_file())


def relative(root, name):
    try:
        return Path(name).resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return name


# Measurement of one tree.


@dataclass
class Tree:
    lengths: dict = field(default_factory=dict)
    functions: dict = field(default_factory=dict)
    duplication: dict = field(default_factory=dict)
    failed: dict = field(default_factory=dict)
    crap_files: set = field(default_factory=set)


def measure(root, paths, found, gaps):
    """Measure every tracked Swift file of the tree at root."""
    tree = Tree()
    files = swift_files(root, paths)
    for name in files:
        text = (root / name).read_text(encoding="utf-8")
        tree.lengths[name] = len(text.splitlines())
        tree.functions[name] = functions_of(text)
    if "complexity" not in gaps:
        measure_complexity(root, files, found, tree)
    if "crap" not in gaps and "complexity" not in tree.failed:
        measure_crap(root, found, tree)
    if "duplication" not in gaps:
        measure_duplication(root, [name for name in files if not is_test(name)], found, tree)
    return tree


def measure_complexity(root, files, found, tree):
    """Set the complexity of each function from SwiftLint; a function with no message has 1."""
    if not files:
        return
    with tempfile.TemporaryDirectory() as tmp:
        config = Path(tmp) / "metric.yml"
        config.write_text(SWIFTLINT_CONFIG)
        cmd = [found.swiftlint, "lint", "--config", str(config), "--reporter", "json", "--no-cache", "--quiet", *files]
        result = subprocess.run(cmd, cwd=root, env=found.env, capture_output=True, text=True, check=False)
    # SwiftLint exits 2 when a message has the severity error, and prints its JSON all the same.
    try:
        messages = json.loads(result.stdout) if result.returncode in (0, 2) else None
    except json.JSONDecodeError:
        messages = None
    if not isinstance(messages, list):
        error = (result.stderr.strip().splitlines() or ["no output"])[-1]
        tree.failed["complexity"] = f"SwiftLint failed with exit code {result.returncode}: {error}"
        return
    for message in messages:
        value = COMPLEXITY_MESSAGE.search(message.get("reason", ""))
        functions = tree.functions.get(relative(root, message.get("file") or ""), [])
        owner = [f for f in functions if f.start <= message.get("line", 0) <= f.line]
        if value and owner:
            owner[-1].complexity = int(value[1])


def measure_crap(root, found, tree):
    """Set the CRAP score of each function: with swift test coverage under Packages/<name>/Sources/.

    ios_coverage.score scores the iOS files with the Screenshots coverage.
    """
    covered = {}
    for package in sorted(root.glob("Packages/*/Package.swift")):
        lines = package_coverage(root, package.parent, found.env)
        if lines is None:
            tree.failed["crap"] = "tests failed"
            return
        covered.update(lines)
    for name, functions in tree.functions.items():
        if is_package_source(name):
            # A file that no test runs is not in the coverage data: none of its lines ran.
            ios_coverage.set_crap(functions, covered.get(name))
            tree.crap_files.add(name)


def package_coverage(root, package, env):
    """Return {file: {line: covered}} for the executable lines of a package, or None when its tests fail."""
    base = ["swift", "test", "--package-path", str(package)]
    test = subprocess.run([*base, "--enable-code-coverage"], cwd=root, env=env, capture_output=True, text=True)
    if test.returncode != 0:
        return None
    path = subprocess.run([*base, "--show-codecov-path"], cwd=root, env=env, capture_output=True, text=True)
    report = Path(path.stdout.strip())
    if path.returncode != 0 or not report.is_file():
        return None
    data = json.loads(report.read_text(encoding="utf-8"))
    return {
        relative(root, entry["filename"]): line_coverage(entry["segments"])
        for export in data["data"]
        for entry in export["files"]
    }


def line_coverage(segments):
    """Return {line: covered} for each executable line, from llvm-cov segments, as llvm-cov counts lines.

    A segment is [line, column, count, has count, is region entry, is gap region].
    """
    found, wrapped, k = {}, None, 0
    last = max((segment[0] for segment in segments), default=0)
    for line in range(1, last + 1):
        on_line = []
        while k < len(segments) and segments[k][0] == line:
            on_line.append(segments[k])
            k += 1
        starts = [s for s in on_line if s[3] and s[4] and not s[5]]
        skipped = bool(on_line) and not on_line[0][3] and on_line[0][4]
        if not skipped and (starts or (wrapped is not None and wrapped[3])):
            counts = [s[2] for s in starts] + ([wrapped[2]] if wrapped is not None and wrapped[3] else [])
            found[line] = max(counts) > 0
        if on_line:
            wrapped = on_line[-1]
    return found


def measure_duplication(root, files, found, tree):
    """Set the number of lines of each file that are in a clone of at least 50 tokens, with jscpd."""
    if not files:
        return
    clone_lines = {name: set() for name in files}
    with tempfile.TemporaryDirectory() as tmp:
        cmd = ["npx", "--yes", f"jscpd@{JSCPD_VERSION}", "--min-tokens", MIN_TOKENS, "--format", "swift"]
        cmd += ["--reporters", "json", "--absolute", "--silent", "--output", tmp, *files]
        result = subprocess.run(cmd, cwd=root, env=found.env, capture_output=True, text=True, check=False)
        report = Path(tmp) / "jscpd-report.json"
        if result.returncode != 0 or not report.is_file():
            tree.failed["duplication"] = "jscpd failed: " + (result.stderr.strip().splitlines() or ["no output"])[0]
            return
        clones = json.loads(report.read_text(encoding="utf-8"))["duplicates"]
    for clone in clones:
        for side in (clone["firstFile"], clone["secondFile"]):
            clone_lines.setdefault(relative(root, side["name"]), set()).update(range(side["start"], side["end"] + 1))
    tree.duplication = {name: len(clone_lines[name]) for name in files}


# Names: `<path>:<Type>.<name>(<labels>:)`, or `<path>:<line>` when two declarations collide.


def collisions(functions):
    names = [f.name for f in functions]
    return {name for name in names if names.count(name) > 1}


def where(path, function, colliding):
    return f"{path}:{function.line}" if function.name in colliding else f"{path}:{function.name}"


def file_rows(path, tree):
    """(metric, value) of each file metric of path."""
    rows = [("file length", tree.lengths.get(path))]
    if not is_test(path):
        rows.append(("duplication", tree.duplication.get(path)))
    return [(metric, value) for metric, value in rows if value is not None]


def function_rows(function):
    """(metric, value) of each function metric: crap for package sources and for iOS files with matching coverage."""
    rows = [("complexity", function.complexity)]
    if function.crap is not None:
        rows.append(("crap", f"{function.crap:.1f}"))
    return rows


# The diff between the merge base and the working tree.


@dataclass
class Change:
    """A Swift file that the diff adds or changes: its old path, its changed head lines, and its hunks."""

    path: str
    old_path: str | None
    lines: set = field(default_factory=set)
    hunks: list = field(default_factory=list)


def changes(root, base):
    status = iter(git(root, "diff", "--find-renames", "--name-status", "-z", base).split("\0"))
    found = {}
    for code in status:
        if not code:
            continue
        old = next(status)
        new = next(status) if code[0] in "RC" else old
        if code[0] != "D" and new.endswith(".swift"):
            found[new] = Change(new, None if code[0] == "A" else old)
    current = None
    for line in git(root, "diff", "--find-renames", "-U0", "--no-color", base).splitlines():
        if line.startswith("+++ "):
            current = found.get(line[6:]) if line != "+++ /dev/null" else None
        elif (match := HUNK.match(line)) and current is not None:
            a, b, c, d = int(match[1]), int(match[2] or "1"), int(match[3]), int(match[4] or "1")
            current.hunks.append((a, b, c, d))
            # A hunk that only deletes lines touches the lines on both sides of the cut.
            current.lines.update(range(c, c + d) if d else (c, c + 1))
    return [found[path] for path in sorted(found)]


def base_line(change, line):
    """Return the base line of a head line, or None when the diff adds or changes it."""
    delta = 0
    for _, b, c, d in change.hunks:
        if d == 0:
            delta += b if line > c else 0
        elif c <= line < c + d:
            return None
        elif line >= c + d:
            delta += b - d
    return line + delta


# The two forms.


def gap_lines(gaps):
    return [f"Not measured: {metric} — {gaps[metric]}" for metric in METRICS if metric in gaps]


def run_gaps(trees):
    """Add a gap for each metric that a run failed to measure in one of the trees."""
    gaps = {}
    for metric in METRICS:
        failed = [where for where, tree in trees.items() if metric in tree.failed]
        if failed:
            reason = trees[failed[0]].failed[metric]
            gaps[metric] = f"{reason} at {' and '.join(failed)}" if reason == "tests failed" else reason
    return gaps


def pr_rows(changed, head, base, gaps):
    for change in changed:
        if change.path not in head.lengths:
            continue
        old = change.old_path
        before = dict(file_rows(old, base)) if old else {}
        for metric, value in file_rows(change.path, head):
            if metric not in gaps:
                yield f"| {metric} | {change.path} | {before.get(metric, NEW)} | {value} |"
        functions = head.functions[change.path]
        base_functions = base.functions.get(old, []) if old else []
        colliding = collisions(functions) | collisions(base_functions)
        # crap needs a scored file at the head, and at the base unless the PR adds the file.
        no_crap = old is not None and old not in base.crap_files
        for function in touched(change, functions):
            line = base_line(change, function.line) if old else None
            match = next((f for f in base_functions if f.line == line), None)
            before = dict(function_rows(match)) if match else {}
            for metric, value in function_rows(function):
                if (metric == "crap" and not no_crap) or metric not in gaps:
                    yield f"| {metric} | {where(change.path, function, colliding)} | {before.get(metric, NEW)} | {value} |"


def touched(change, functions):
    return [f for f in functions if change.lines & set(range(f.start, f.end + 1))]


def codebase_rows(head, gaps):
    for path in sorted(head.lengths):
        for metric, value in file_rows(path, head):
            if metric not in gaps:
                yield f"| {metric} | {path} | {value} |"
        colliding = collisions(head.functions[path])
        for function in head.functions[path]:
            for metric, value in function_rows(function):
                if metric == "crap" or metric not in gaps:
                    yield f"| {metric} | {where(path, function, colliding)} | {value} |"


@contextmanager
def worktree(root, commit):
    """Check out commit in a temporary git worktree, with its own .build folders, and remove it after."""
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "base"
        git(root, "worktree", "add", "--detach", "--quiet", str(path), commit)
        try:
            yield path
        finally:
            git(root, "worktree", "remove", "--force", str(path))


def merge_base(root, ref):
    try:
        return git(root, "merge-base", ref, "HEAD").strip()
    except subprocess.CalledProcessError:
        return None


def pr_report(root, ref, found, branch):
    header = ["| Metric | Where | Base | Head |", "|---|---|---|---|"]
    commit = merge_base(root, ref)
    if commit is None:
        return header + [f"Not measured: {metric} — no merge base with {ref}" for metric in METRICS]
    gaps = tool_gaps(found)
    changed = changes(root, commit)
    paths = stack_paths(root)
    if not any(is_measured(change.path, paths) for change in changed):
        return header + gap_lines(gaps)
    head = measure(root, paths, found, gaps)
    with worktree(root, commit) as path:
        base = measure(path, paths, found, gaps)
    gaps |= run_gaps({"base": base, "head": head})
    files = [c for c in changed if is_ios(c.path, paths) and touched(c, head.functions.get(c.path, []))]
    if files and "complexity" not in gaps:
        sha = git(root, "rev-parse", "HEAD").strip()
        coverage = ios_coverage.head_coverage(root, branch, codebase=False)
        reasons = ios_coverage.score(root, sha, [c.path for c in files], coverage, head)
        olds = [c.old_path for c in files if c.old_path in base.functions and c.path in head.crap_files]
        if olds:
            reasons += ios_coverage.score(root, commit, olds, ios_coverage.base_coverage(root, commit), base)
        add_crap_reasons(gaps, reasons)
    return header + list(pr_rows(changed, head, base, gaps)) + gap_lines(gaps)


def add_crap_reasons(gaps, reasons):
    """Join the iOS reasons to the `crap` reason, so the report prints one `Not measured: crap` line."""
    if reasons:
        gaps["crap"] = "; ".join([gaps["crap"], *reasons] if "crap" in gaps else reasons)


def codebase_report(root, found, branch):
    gaps = tool_gaps(found)
    paths = stack_paths(root)
    head = measure(root, paths, found, gaps)
    gaps |= run_gaps({"head": head})
    files = [path for path in head.functions if is_ios(path, paths)]
    if files and "complexity" not in gaps:
        sha = git(root, "rev-parse", "HEAD").strip()
        coverage = ios_coverage.head_coverage(root, branch, codebase=True)
        add_crap_reasons(gaps, ios_coverage.score(root, sha, files, coverage, head))
    return ["| Metric | Where | Value |", "|---|---|---|", *codebase_rows(head, gaps), *gap_lines(gaps)]


def head_line(root):
    sha = git(root, "rev-parse", "HEAD").strip()
    dirty = git(root, "status", "--porcelain", "--untracked-files=no").strip()
    return f"Head: {sha}-dirty" if dirty else f"Head: {sha}"


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    forms = parser.add_mutually_exclusive_group()
    forms.add_argument("--base", default="origin/main", help="the PR base (default: origin/main)")
    forms.add_argument("--codebase", action="store_true", help="print the codebase form")
    parser.add_argument("--branch", help="the branch of the head, for its iOS coverage (default: the current one)")
    args = parser.parse_args(argv)
    root = Path(git(Path.cwd(), "rev-parse", "--show-toplevel").strip())
    branch = args.branch or git(root, "rev-parse", "--abbrev-ref", "HEAD").strip()
    found = find_tools()
    body = codebase_report(root, found, branch) if args.codebase else pr_report(root, args.base, found, branch)
    print("\n".join([head_line(root), tools_line(found), "", *body]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
