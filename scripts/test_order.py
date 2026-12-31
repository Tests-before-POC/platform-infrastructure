import collections
import os
import unittest

from order import ORDERS, parse, render, repository_exists

BODY = """### Team

team-b

### Application name

ideas

### Environments

- [X] TEST
- [x] UAT
- [ ] PROD

### Size

medium

### Code repository

demo-ideas-app

### Service open to users

ui:8080

### Databases

ideas=ideas-service
votes=votes-service
"""


class OrderTest(unittest.TestCase):
    def test_form_becomes_a_file(self):
        self.assertEqual(render(parse(BODY)), (
            "code_repo: demo-ideas-app\nenvironments: [test, uat]\nsize: medium\n"
            "entry: { service: ui, port: 8080 }\ndatabases: { ideas: ideas-service, votes: votes-service }\n"))

    def test_no_database(self):
        body = BODY.replace("ideas=ideas-service\nvotes=votes-service", "_No response_")
        self.assertIn("databases: {}\n", render(parse(body)))

    def test_wrong_answers_are_refused(self):
        for old, new in (("team-b", "../../x"), ("team-b", "team-unknown"), ("medium", "huge"), ("\nideas\n", "\nideas for team c\n"), ("demo-ideas-app", "team-b-config"), ("votes=votes", "ideas=votes"), ("ui:8080", "ui"), ("ideas=ideas-service", "a: b"),
                         ("[X]", "[ ]"), ("\nideas\n", "\nideas\nsize: x\n")):
            with self.subTest(new), self.assertRaises(ValueError):
                parse(BODY.replace(old, new).replace("[x]", "[ ]") if new == "[ ]" else BODY.replace(old, new))

    def test_all_mistakes_are_listed_at_once(self):
        with self.assertRaises(ValueError) as e:
            parse(BODY.replace("ui:8080", "ui 8021").replace("ideas=ideas-service", "ideas"))
        self.assertIn("ui 8021", str(e.exception))
        self.assertIn("Databases", str(e.exception))

    def test_message_repeats_the_answer_and_explains_the_rule(self):
        with self.assertRaisesRegex(ValueError, "Application name: you wrote `ideas for team c`.*no spaces"):
            parse(BODY.replace("\nideas\n", "\nideas for team c\n"))

    def test_name_and_repository_of_another_team_are_refused(self):
        with self.assertRaises(ValueError) as e:
            parse(BODY.replace("team-b", "team-a"))
        self.assertIn("`ideas` already belongs to `team-b`", str(e.exception))
        self.assertIn("`demo-ideas-app` already belongs to `team-b/ideas`", str(e.exception))

    def test_older_order_keeps_its_configuration_repository(self):
        text = render(parse(BODY), "config_repo: demo-ideas-config\nenvironments: [test]\n")
        self.assertTrue(text.startswith("code_repo: demo-ideas-app\nconfig_repo: demo-ideas-config\nenvironments: [test, uat]\n"))

    def test_code_repository_has_to_exist(self):
        with self.assertRaisesRegex(ValueError, "`demo-ideas-app` does not exist in this organisation"):
            parse(BODY, lambda name: False)

    @unittest.skipUnless(os.environ.get("GH_TOKEN"), "asks GitHub, so it runs only in the pipeline")
    def test_github_knows_which_repositories_exist(self):
        self.assertTrue(repository_exists("platform-workflows"))
        self.assertFalse(repository_exists("no-such-repository"))

    def test_issue_written_with_an_older_form(self):
        with self.assertRaisesRegex(ValueError, "Code repository: your issue does not have this field"):
            parse(BODY.replace("### Code repository", "### Configuration repository"))

    def test_names_in_the_repository_are_unique(self):  # also covers files written by hand
        names = collections.Counter(f.stem for f in ORDERS.glob("*/*.yaml"))
        self.assertEqual([n for n, c in names.items() if c > 1], [])


if __name__ == "__main__":
    unittest.main()
