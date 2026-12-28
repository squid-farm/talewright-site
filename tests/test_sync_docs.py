from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))

from sync_docs import rewrite_links


class RewriteLinksTests(unittest.TestCase):
    def test_wrapped_and_single_line_links_use_the_same_target_resolution(self):
        source = (
            "[Wrapped](\n  playing-and-saving.md#updating-a-story-with-existing-saves)\n"
            "[Single](playing-and-saving.md#updating-a-story-with-existing-saves)\n"
            "[External](\n  https://example.com/page#section)\n"
            "[Unpublished](\n  debugger-test-plan.md#details)\n"
            "[Windows](\r\n\tplaying-and-saving.md#section)\r\n"
        )
        expected = (
            "[Wrapped](\n  playing-and-saving.html#updating-a-story-with-existing-saves)\n"
            "[Single](playing-and-saving.html#updating-a-story-with-existing-saves)\n"
            "[External](\n  https://example.com/page#section)\n"
            "[Unpublished](\n  https://github.com/squid-farm/talewright/blob/main/"
            "docs/guide/debugger-test-plan.md#details)\n"
            "[Windows](\r\n\tplaying-and-saving.html#section)\r\n"
        )
        public = {"guide/language-versions.md", "guide/playing-and-saving.md"}

        self.assertEqual(rewrite_links(source, "guide/language-versions.md", public, set()), expected)

    def test_wrapped_link_lookalikes_in_code_are_untouched(self):
        source = (
            "```\n[Example](\nplaying-and-saving.md#section)\n```\n"
            "~~~markdown\n[Example](\nplaying-and-saving.md#section)\n~~~\n"
            "`[Example](`\nplaying-and-saving.md#section)\n"
            "[Example](\n`playing-and-saving.md#section)`\n"
            "`[Single](playing-and-saving.md#section)`\n"
            "`[Wrapped](\nplaying-and-saving.md#section)`\n"
            "``[Wrapped](\nplaying-and-saving.md#section)``\n"
            "[Example](\n```\nplaying-and-saving.md#section)\n```\n"
        )
        public = {"guide/playing-and-saving.md"}

        self.assertEqual(rewrite_links(source, "guide/language-versions.md", public, set()), source)

    def test_single_line_link_with_backticks_on_separate_lines(self):
        source = (
            "`unmatched\n\n[Single](playing-and-saving.md#section)\n"
            "[Wrapped](\nplaying-and-saving.md#section)\n\n`code`\n"
        )
        expected = (
            "`unmatched\n\n[Single](playing-and-saving.html#section)\n"
            "[Wrapped](\nplaying-and-saving.html#section)\n\n`code`\n"
        )

        self.assertEqual(
            rewrite_links(source, "guide/language-versions.md", {"guide/playing-and-saving.md"}, set()),
            expected,
        )

    def test_code_spans_require_matching_backtick_runs(self):
        code = (
            "``a`[Example](\nplaying-and-saving.md#section)`b`c``\n"
            "``a```[Single](playing-and-saving.md#section)\n"
            "[Wrapped](\nplaying-and-saving.md#section)```b``\n"
        )
        link = "`unmatched [Link](\nplaying-and-saving.md#section)``\n"
        public = {"guide/playing-and-saving.md"}

        self.assertEqual(
            rewrite_links(code + link, "guide/language-versions.md", public, set()),
            code + link.replace(".md", ".html"),
        )


if __name__ == "__main__":
    unittest.main()
