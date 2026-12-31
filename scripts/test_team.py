import pathlib
import unittest

from team import FORM, add, requested, teams

form = FORM.read_text(encoding="utf-8")


class TeamTest(unittest.TestCase):
    def test_new_team_joins_the_list_and_nothing_else_changes(self):
        new = add(form, "team-new")
        self.assertEqual(teams(new), teams(form) + ["team-new"])
        self.assertEqual(new.replace("        - team-new\n", ""), form)

    def test_known_team_changes_nothing(self):
        self.assertEqual(add(form, teams(form)[0]), form)

    def test_name(self):
        self.assertEqual(requested("### Team name\r\n\r\nteam-c\r\n\r\n### Purpose\r\n\r\nNotes"), "team-c")
        for bad in ("Team C", "team-", "team-c\n        - x: y", "_No response_", "../x"):
            with self.subTest(bad):
                if bad.startswith("team-c"):
                    self.assertEqual(requested(f"### Team name\n\n{bad}"), "team-c")  # only the first line counts
                else:
                    self.assertRaises(ValueError, requested, f"### Team name\n\n{bad}\n")

    def test_every_team_with_an_order_is_on_the_list(self):
        folders = {p.name for p in pathlib.Path(FORM.parents[2], "orders").iterdir() if p.is_dir()}
        self.assertLessEqual(folders, set(teams(form)))


if __name__ == "__main__":
    unittest.main()
