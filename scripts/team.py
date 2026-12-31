"""Adds a team from the new team form (body of an issue) to the list in the order form. Usage: team.py < body"""
import pathlib
import re
import sys

FORM = pathlib.Path(__file__).parent.parent / ".github" / "ISSUE_TEMPLATE" / "order.yml"
NAME = r"team-[a-z0-9]{1,10}"
LINE = re.compile(rf"^ +- ({NAME})\n", re.M)


def teams(form):
    return LINE.findall(form)


def requested(body):
    found = re.search(r"^### Team name\s+(.+?)\s*$", body.replace("\r", ""), re.M)
    if not found or not re.fullmatch(NAME, found[1]):
        raise ValueError("- Team name: expected `team-` and up to 10 small letters or digits, like `team-c`")
    return found[1]


def add(form, team):
    if team in teams(form):
        return form
    last = list(LINE.finditer(form))[-1]
    return form[:last.end()] + last[0].replace(last[1], team) + form[last.end():]


if __name__ == "__main__":
    try:
        name = requested(sys.stdin.read())
    except ValueError as e:
        sys.exit(str(e))
    FORM.write_text(add(FORM.read_text(encoding="utf-8"), name), encoding="utf-8", newline="\n")
    print(name)
