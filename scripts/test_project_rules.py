"""Tests for Nap Time's project rules: the Stacks row in .claude/craft.md and docs/engineering.md (CRAFT-118).

Run: python3 -m unittest discover -s scripts -p 'test_*.py'
"""

import pathlib
import re
import unittest

import git_files
import metric_report

ROOT = pathlib.Path(__file__).resolve().parent.parent
CRAFT_CONFIG = ROOT / ".claude" / "craft.md"
PROJECT_RULES = ROOT / "docs" / "engineering.md"
CLAUDE_MD = ROOT / "CLAUDE.md"

STACK_PATHS = ["App/", "Packages/", "Store/", "StoreTests/", "UITests/", "Widget/"]
RULE_SECTIONS = {
    "Logging": ["One log subsystem."],
    "Store and CloudKit": ["Debug-only schema run."],
    "Tests and CI": [
        "Test mode is the same on every run.",
        "A screenshot per entry point.",
        "Keep the Screenshots skip list true.",
        "CI pins its actions and tools.",
        "One installer for pinned release tools.",
        "Python scripts use the standard library.",
        "One git helper for scripts.",
        "One home for shared test helpers.",
        "Scan Swift through swift_names.",
        "Build test sleeps with the shared fixtures.",
    ],
}
# Each `## In CLAUDE.md` bullet, with a phrase that its CLAUDE.md line holds.
CLAUDE_RULES = {
    "Unknown skills.": "If a skill is unknown",
    "Every change through craft.": "Every code change goes through craft.",
    "XcodeGen project.": "`project.yml` is the source of the Xcode project.",
    "Logic in Core.": "All pure logic lives in `Packages/Core`",
    "Store in NapTimeStore.": "The family store lives in the framework target `NapTimeStore`",
    "Test seam:": "**Test seam:**",
    "swift format lint.": "`swift format lint --strict` is the linter.",
    "No third-party Swift packages.": "No third-party Swift packages",
    "Xcode and Swift versions together.": "`.xcode-version` and `.swift-version` change together",
    "No personal data.": "The code holds no personal data.",
}
# The craft-only line of CLAUDE.md, as the craft README "Upgrade to 3.0" gives it.
CRAFT_ONLY_LINE = (
    "Every code change goes through craft. Start with `craft:plan`, for one ticket or a bigger piece of work."
    " Never edit code outside a craft step."
)
# A rule from an approved lesson, as craft:merge writes it.
LESSON_RULE = "- **Name the clock.** A rule about time takes the time. Source: lesson, https://github.com/vanoostrum/nap-time/pull/99"
# A rule from a rule candidate of the Findings log, as craft:rules writes it, with a codebase review as its source.
FINDING_RULE = "- **Name the store.** A store has one name. Source: Findings log #7, Codebase review: 2026-12-08"
# The source of a lesson, or of a rule candidate from the Findings log: a PR URL or a codebase review.
LESSON_SOURCE = re.compile(
    r"Source: (lesson|Findings log #\d+), (https://github\.com/[\w.-]+/[\w.-]+/pull/\d+|Codebase review: \d{4}-\d{2}-\d{2})$"
)
BULLET_NAME = re.compile(r"^- \*\*(?P<name>.+?)\*\*")
LINK = re.compile(r"\(\.\./CLAUDE\.md\?plain=1#L(?P<line>\d+)\)")
CODE_PATH = re.compile(r"`([^`]+)`")
ONE_CODE_PATH = re.compile(r"^`[^`]+`$")
SENTENCE_END = re.compile(r"(?<=[.!?])\s+")
# A sentence this short is a phrase, not a copy.
MIN_COPY_WORDS = 4


def project_rules():
    return PROJECT_RULES.read_text(encoding="utf-8")


def with_lessons():
    """The rules after craft wrote an approved lesson in a topic section, and a rule candidate in `## Lessons`."""
    text = project_rules().replace("\n\n## Store and CloudKit\n", f"\n{LESSON_RULE}\n\n## Store and CloudKit\n", 1)
    return text.replace("\n## In CLAUDE.md\n", f"\n## Lessons\n\n{FINDING_RULE}\n\n## In CLAUDE.md\n", 1)


def with_metrics():
    """The rules with a project threshold, in `## Metrics` just before `## In CLAUDE.md`."""
    table = "## Metrics\n\n| Metric | Threshold |\n|---|---|\n| `file length` | 900 |\n"
    return with_lessons().replace("\n## In CLAUDE.md\n", f"\n{table}\n## In CLAUDE.md\n", 1)


TEXTS = {"as-is": project_rules, "with-lessons": with_lessons, "with-metrics": with_metrics}


def headings(text):
    return re.findall(r"^## (.+)$", text, re.MULTILINE)


def section(text, heading):
    """The body of `## <heading>`, up to the next `## `."""
    match = re.search(rf"^## {re.escape(heading)}\n(.*?)(?=^## |\Z)", text, re.MULTILINE | re.DOTALL)
    return match.group(1) if match else ""


def bullets(text, heading):
    """Each bullet of a section, joined into one line."""
    body = section(text, heading)
    return [" ".join(("- " + chunk).split()) for chunk in re.split(r"^- ", body, flags=re.MULTILINE)[1:]]


def tracked(pattern):
    return git_files.git(ROOT, "ls-files", "--", pattern).split()


class StacksTests(unittest.TestCase):
    def test_stacks_maps_the_six_swift_folders_to_swift_ios(self):
        self.assertEqual(metric_report.stack_paths(ROOT), tuple(STACK_PATHS))

    def test_each_stacks_path_exists(self):
        for path in metric_report.stack_paths(ROOT):
            with self.subTest(path=path):
                self.assertTrue((ROOT / path).is_dir())

    def test_every_tracked_swift_file_is_under_a_stacks_path(self):
        paths = metric_report.stack_paths(ROOT)
        outside = [name for name in tracked("*.swift") if not name.startswith(paths)]
        self.assertEqual(outside, [])

    def test_no_stacks_path_holds_a_python_file(self):
        paths = metric_report.stack_paths(ROOT)
        inside = [name for name in tracked("*.py") if name.startswith(paths)]
        self.assertEqual(inside, [])


class FormatTests(unittest.TestCase):
    def test_the_title_and_the_layer_line_come_first(self):
        lines = [line for line in project_rules().splitlines() if line]
        self.assertEqual(lines[0], "# Engineering rules")
        self.assertIn("project rules win over the `swift-ios` profile and the shared rules", lines[1])

    def test_the_sections_come_in_order(self):
        topics = list(RULE_SECTIONS)
        expected = {
            "as-is": [*topics, "In CLAUDE.md"],
            "with-lessons": [*topics, "Lessons", "In CLAUDE.md"],
            "with-metrics": [*topics, "Lessons", "Metrics", "In CLAUDE.md"],
        }
        for name, text in TEXTS.items():
            with self.subTest(text=name):
                self.assertEqual(headings(text()), expected[name])

    def test_each_topic_section_holds_its_rules(self):
        text = project_rules()
        for heading, names in RULE_SECTIONS.items():
            with self.subTest(section=heading):
                found = [BULLET_NAME.match(bullet).group("name") for bullet in bullets(text, heading)]
                self.assertEqual(found, names)

    def test_each_rule_starts_with_a_bold_name_and_ends_with_its_source(self):
        for name, text in TEXTS.items():
            for heading in [*RULE_SECTIONS, "Lessons"]:
                for bullet in bullets(text(), heading):
                    with self.subTest(text=name, rule=bullet[:40]):
                        self.assertRegex(bullet, BULLET_NAME)
                        last = bullet.rsplit(" Source: ", 1)
                        self.assertEqual(len(last), 2, "no Source:")
                        is_lesson = LESSON_SOURCE.search(bullet)
                        self.assertTrue(is_lesson or ONE_CODE_PATH.match(last[1].split(", ")[0]))

    def test_each_source_path_exists(self):
        for heading in RULE_SECTIONS:
            for bullet in bullets(project_rules(), heading):
                sources = bullet.rsplit(" Source: ", 1)[1].rstrip(".")
                for path in CODE_PATH.findall(sources):
                    with self.subTest(path=path):
                        self.assertTrue((ROOT / path).exists())

    def test_each_rule_cites_a_code_path(self):
        """No rule only restates an ADR: each cites a path outside docs/adr/ (decision 20). A lesson cites its PR."""
        for heading in RULE_SECTIONS:
            for bullet in bullets(project_rules(), heading):
                if LESSON_SOURCE.search(bullet):
                    continue
                with self.subTest(rule=bullet[:40]):
                    paths = CODE_PATH.findall(bullet.rsplit(" Source: ", 1)[1])
                    self.assertTrue([path for path in paths if not path.startswith("docs/adr/")])

    def test_the_in_claude_md_section_comes_last(self):
        self.assertEqual(headings(project_rules())[-1], "In CLAUDE.md")


class ClaudeLinkTests(unittest.TestCase):
    def claude_lines(self):
        return CLAUDE_MD.read_text(encoding="utf-8").splitlines()

    def linked(self):
        """(bold name, line number) of each `## In CLAUDE.md` bullet."""
        found = []
        for bullet in bullets(project_rules(), "In CLAUDE.md"):
            name, link = BULLET_NAME.match(bullet).group("name"), LINK.search(bullet)
            self.assertIsNotNone(link, bullet)
            found.append((name, int(link.group("line"))))
        return found

    def test_the_section_links_each_claude_md_rule(self):
        self.assertEqual([name for name, _ in self.linked()], list(CLAUDE_RULES))

    def test_each_link_points_to_the_line_of_its_rule(self):
        lines = self.claude_lines()
        for name, number in self.linked():
            with self.subTest(rule=name):
                self.assertIn(CLAUDE_RULES[name], lines[number - 1])

    def test_the_craft_only_line_starts_with_craft_plan(self):
        """Craft 3 has no spec step: every change starts with craft:plan (CRAFT-351)."""
        self.assertIn(CRAFT_ONLY_LINE, self.claude_lines())

    def test_no_sentence_of_a_linked_line_is_copied(self):
        lines, text = self.claude_lines(), project_rules()
        for _, number in self.linked():
            for sentence in SENTENCE_END.split(lines[number - 1].lstrip("- ")):
                if len(sentence.split()) >= MIN_COPY_WORDS:
                    with self.subTest(sentence=sentence):
                        self.assertNotIn(sentence, text)


if __name__ == "__main__":
    unittest.main()
