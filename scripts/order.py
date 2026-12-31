"""Turns the order form (body of an issue) into orders/<team>/<application>.yaml. Usage: order.py < body"""
import pathlib
import re
import sys

from team import FORM, NAME, teams

FIELDS = {
    "team": ("Team", NAME, "choose a team from the list"),
    "application": ("Application name", r"[a-z][a-z0-9-]{1,18}[a-z0-9]", "one short name, 3-20 small letters, digits or dashes, no spaces and no team name, like `notes`"),
    "code_repo": ("Code repository", r"(?!.*-config$)[a-z0-9][a-z0-9._-]{1,79}", "only the name of the repository with the code, no address, like `demo-notes-app`"),
    "size": ("Size", r"small|medium", "choose `small` or `medium`"),
    "entry": ("Service open to users", r"[a-z][a-z0-9-]{1,40}:\d{2,5}", "name of the service, colon, port, no spaces, like `web:8080`"),
}
ORDERS = FORM.parents[2] / "orders"
DATABASE = r"([a-z][a-z0-9]{1,20})=([a-z][a-z0-9-]{1,40})"


def quote(text):
    """The answer of the author, safe to repeat in a comment."""
    text = " ".join(text.replace("`", "'").split())
    return f"you wrote `{text[:60]}`" if text else "this field is empty"


def taken(order, folder=ORDERS):
    """The application name becomes the address and a code repository builds one application, so both must be unique."""
    errors = []
    for f in sorted(folder.glob("*/*.yaml")):
        if (f.parent.name, f.stem) == (order["team"], order["application"]):
            continue
        if f.stem == order["application"]:
            errors.append(f"- Application name: `{f.stem}` already belongs to `{f.parent.name}`. Choose another name")
        if f"code_repo: {order['code_repo']}\n" in f.read_text(encoding="utf-8"):
            errors.append(f"- Code repository: `{order['code_repo']}` already belongs to `{f.parent.name}/{f.stem}`. Every application has its own")
    return errors


def parse(body):
    """GitHub writes a form as '### Label', an empty line and the answer."""
    parts = re.split(r"^### (.+)$", body.replace("\r", ""), flags=re.M)
    answers = {k.strip(): v.strip().replace("_No response_", "") for k, v in zip(parts[1::2], parts[2::2])}
    order, errors = {}, []
    for key, (label, pattern, rule) in FIELDS.items():
        order[key] = answers.get(label, "")
        if not re.fullmatch(pattern, order[key]):
            errors.append(f"- {label}: {quote(order[key])}. Expected: {rule}")
    if re.fullmatch(NAME, order["team"]) and order["team"] not in teams(FORM.read_text(encoding="utf-8")):
        errors.append(f"- Team: `{order['team']}` is not on the list yet. Request a new team first")
    order["environments"] = [e for e in ("test", "uat", "prod") if re.search(rf"- \[[xX]\] {e.upper()}\b", answers.get("Environments", ""))]
    if not order["environments"]:
        errors.append("- Environments: choose at least one")
    errors += taken(order)
    order["databases"] = []
    for line in filter(None, map(str.strip, answers.get("Databases", "").splitlines())):
        found = re.fullmatch(DATABASE, line)
        if not found:
            errors.append(f"- Databases: {quote(line)}. Expected: database, equals sign, service, no spaces, each in its own line, like `notes=notes-service`")
            continue
        order["databases"].append(found.groups())
    if len({d for d, _ in order["databases"]}) < len(order["databases"]):
        errors.append("- Databases: every database name can appear only once")
    if errors:
        raise ValueError("\n".join(errors))
    return order


def render(o, before=""):
    """before: the current file. An older order keeps the configuration repository it already uses."""
    old = re.search(r"^config_repo: .+\n", before, re.M)
    service, port = o["entry"].split(":")
    databases = ", ".join(f"{d}: {s}" for d, s in o["databases"])
    return (f"code_repo: {o['code_repo']}\n{old[0] if old else ''}environments: [{', '.join(o['environments'])}]\nsize: {o['size']}\n"
            f"entry: {{ service: {service}, port: {port} }}\ndatabases: {{{' ' + databases + ' ' if databases else ''}}}\n")


if __name__ == "__main__":
    try:
        order = parse(sys.stdin.read())
    except ValueError as e:
        sys.exit(str(e))
    path = pathlib.Path("orders", order["team"], f"{order['application']}.yaml")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(render(order, path.read_text(encoding="utf-8") if path.exists() else ""), encoding="utf-8", newline="\n")
    print(path.as_posix())
