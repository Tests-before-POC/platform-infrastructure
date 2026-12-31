import unittest

from order import parse, render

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

### Configuration repository

demo-ideas-config

### Service open to users

ui:8080

### Databases

ideas=ideas-service
votes=votes-service
"""


class OrderTest(unittest.TestCase):
    def test_form_becomes_a_file(self):
        self.assertEqual(render(parse(BODY)), (
            "config_repo: demo-ideas-config\nenvironments: [test, uat]\nsize: medium\n"
            "entry: { service: ui, port: 8080 }\ndatabases: { ideas: ideas-service, votes: votes-service }\n"))

    def test_no_database(self):
        body = BODY.replace("ideas=ideas-service\nvotes=votes-service", "_No response_")
        self.assertIn("databases: {}\n", render(parse(body)))

    def test_wrong_answers_are_refused(self):
        for old, new in (("team-b", "../../x"), ("team-b", "team-unknown"), ("medium", "huge"), ("ui:8080", "ui"), ("ideas=ideas-service", "a: b"),
                         ("[X]", "[ ]"), ("\nideas\n", "\nideas\nsize: x\n")):
            with self.subTest(new), self.assertRaises(ValueError):
                parse(BODY.replace(old, new).replace("[x]", "[ ]") if new == "[ ]" else BODY.replace(old, new))

    def test_all_mistakes_are_listed_at_once(self):
        with self.assertRaises(ValueError) as e:
            parse(BODY.replace("ui:8080", "ui 8021").replace("ideas=ideas-service", "ideas"))
        self.assertIn("ui:8080", str(e.exception))
        self.assertIn("Databases", str(e.exception))


if __name__ == "__main__":
    unittest.main()
