"""Adds a team from the new team form (body of an issue) to the list in the order form. Usage: team.py < body

Exit code 3 means a mistake in the form. Any other error is a problem of this script.
"""
import pathlib
import re
import sys

FORM = pathlib.Path(__file__).parent.parent / ".github" / "ISSUE_TEMPLATE" / "order.yml"
NAME = r"team-[a-z0-9]{1,10}"
LINE = re.compile(rf"^ +- ({NAME})\n", re.M)
CHANGED = "your issue does not have this field, because the form has changed. Close it and send a new one"


def answers_of(body):
    """GitHub writes a form as '### Label', an empty line and the answer. A label repeated inside an answer does not count."""
    parts, answers = re.split(r"^### (.+)$", body.replace("\r", ""), flags=re.M), {}
    for label, answer in zip(parts[1::2], parts[2::2]):
        answers.setdefault(label.strip(), answer.strip().replace("_No response_", ""))
    return answers


def teams(form):
    return LINE.findall(form)


def requested(body):
    name = answers_of(body).get("Team name", "")
    if not re.fullmatch(NAME, name):
        raise ValueError("- Team name: expected `team-` and up to 10 small letters or digits, like `team-c`")
    return name


def add(form, team):
    if team in teams(form):
        return form
    last = list(LINE.finditer(form))[-1]
    return form[:last.end()] + last[0].replace(last[1], team) + form[last.end():]


if __name__ == "__main__":
    try:
        name = requested(sys.stdin.read())
    except ValueError as e:
        print(e, file=sys.stderr)
        sys.exit(3)
    FORM.write_text(add(FORM.read_text(encoding="utf-8"), name), encoding="utf-8", newline="\n")
    print(name)
