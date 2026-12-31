"""Turns the order form (body of an issue) into orders/<team>/<application>.yaml. Usage: order.py < body"""
import pathlib
import re
import sys

FIELDS = {
    "team": ("Team", r"team-[a-z0-9]{1,10}"),
    "application": ("Application name", r"[a-z][a-z0-9-]{1,18}[a-z0-9]"),
    "config_repo": ("Configuration repository", r"[a-z0-9-]{3,50}"),
    "size": ("Size", r"small|medium"),
    "entry": ("Service open to users", r"[a-z][a-z0-9-]{1,40}:\d{2,5}"),
}
DATABASE = r"([a-z][a-z0-9]{1,20})=([a-z][a-z0-9-]{1,40})"


def parse(body):
    """GitHub writes a form as '### Label', an empty line and the answer."""
    parts = re.split(r"^### (.+)$", body.replace("\r", ""), flags=re.M)
    answers = {k.strip(): v.strip().replace("_No response_", "") for k, v in zip(parts[1::2], parts[2::2])}
    order = {}
    for key, (label, pattern) in FIELDS.items():
        order[key] = answers.get(label, "")
        if not re.fullmatch(pattern, order[key]):
            raise ValueError(f"Field '{label}' is empty or has a wrong format")
    order["environments"] = [e for e in ("test", "uat", "prod") if re.search(rf"- \[[xX]\] {e.upper()}\b", answers.get("Environments", ""))]
    if not order["environments"]:
        raise ValueError("Choose at least one environment")
    order["databases"] = []
    for line in filter(None, map(str.strip, answers.get("Databases", "").splitlines())):
        found = re.fullmatch(DATABASE, line)
        if not found:
            raise ValueError("Write every database as name=service, one per line")
        order["databases"].append(found.groups())
    return order


def render(o):
    service, port = o["entry"].split(":")
    databases = ", ".join(f"{d}: {s}" for d, s in o["databases"])
    return (f"config_repo: {o['config_repo']}\nenvironments: [{', '.join(o['environments'])}]\nsize: {o['size']}\n"
            f"entry: {{ service: {service}, port: {port} }}\ndatabases: {{{' ' + databases + ' ' if databases else ''}}}\n")


if __name__ == "__main__":
    try:
        order = parse(sys.stdin.read())
    except ValueError as e:
        sys.exit(str(e))
    path = pathlib.Path("orders", order["team"], f"{order['application']}.yaml")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(render(order), encoding="utf-8", newline="\n")
    print(path.as_posix())
