"""Tests for the clip tools' defaults and the lint's move-key check.

  python -m unittest discover -s tools/mocap
"""
from __future__ import annotations

import contextlib
import glob
import io
import json
import os
import sys
import tempfile
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import cliplint  # noqa: E402
import convert  # noqa: E402
import keyed  # noqa: E402
import lineup  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, "..", ".."))


def lint(*args: str) -> tuple[int, str]:
    out = io.StringIO()
    with mock.patch.object(sys, "argv", ["cliplint.py", *args]), contextlib.redirect_stdout(out):
        code = cliplint.main()
    return code, out.getvalue()


class ClipLintMoveKeys(unittest.TestCase):
    def test_unknown_move_key_is_an_error(self):
        source = next(p for p in sorted(glob.glob(os.path.join(REPO, "src", "*.Motion.Clips.Moves.*.luau")))
                      if 'move = "Jab"' in open(p, encoding="utf-8").read())
        text = open(source, encoding="utf-8").read()
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, os.path.basename(source))
            for move, expected in (("Jab", 0), ("NoSuchMove", 1)):
                with open(path, "w", encoding="utf-8", newline="\n") as fh:
                    fh.write(text.replace('move = "Jab"', f'move = "{move}"'))
                code, out = lint(path)
                self.assertEqual(code, expected, out)
            self.assertIn("'NoSuchMove'", out)

    def test_only_move_tables_count(self):
        rows = "\n".join(f"### 5.{i} {f.upper()} — style (2 moves)\n\n| key | name |\n|---|---|\n| Jab | Jab |\n"
                         f"| Kick **new** | Kick |\n\n| combo | damage |\n|---|---|\n| Bogus | 9 |\n"
                         for i, f in enumerate(cliplint.ROSTER, 1))
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "movesets.md")
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(rows)
            self.assertEqual(cliplint.movesets(path), {f: {"Jab", "Kick"} for f in cliplint.ROSTER})
            with open(path, "w", encoding="utf-8") as fh:
                fh.write("## 6. Movesets\n\nMoved.\n")
            with self.assertRaises(ValueError):
                cliplint.movesets(path)


class DefaultPaths(unittest.TestCase):
    def test_keyed_finds_the_repo_clips_without_clips_flag(self):
        spec = os.path.join(HERE, "specs", "example-keyed.json")
        with tempfile.TemporaryDirectory() as tmp:
            with mock.patch.object(sys, "argv", ["keyed.py", "--spec", spec, "--out", tmp]), contextlib.redirect_stdout(io.StringIO()):
                keyed.main()
            self.assertEqual(len(os.listdir(tmp)), len(json.load(open(spec, encoding="utf-8-sig"))["clips"]))

    def test_convert_resolves_catalog_ids(self):
        catalog = {e["id"]: e for e in json.load(open(convert.DEFAULT_CATALOG, encoding="utf-8-sig"))}
        entry = convert.merged_spec({"catalog": "accad-male2-e1-jableft"}, catalog)
        self.assertLess(entry["range"][0], entry["range"][1])

    def test_lineup_reads_the_repo_styles(self):
        class BodyNeeded(Exception):
            """Raised in place of loading the reference body, whose capture is not in the repo."""

        with tempfile.TemporaryDirectory() as tmp:
            with mock.patch.object(sys, "argv", ["lineup.py", "--out", tmp]), \
                    mock.patch.object(lineup.clipsheet, "reference_body", side_effect=BodyNeeded):
                with self.assertRaises(BodyNeeded):
                    lineup.main()


if __name__ == "__main__":
    unittest.main()
