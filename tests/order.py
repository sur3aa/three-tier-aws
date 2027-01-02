"""Is everything a server needs there before the server starts?

A server downloads its container the moment it boots. If the route out isn't there yet, that fails, and
nothing in a plan shows it. This reads the order from `tofu graph`.

    python3 tests/order.py
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
NEEDS = [(f"module.{tier}.aws_autoscaling_group.main", before, why) for tier in ("web", "app") for before, why in (
    ("aws_nat_gateway.main", "the way out"),
    ("aws_route_table_association.private", "the route to it"),
    (f"module.{tier}.aws_vpc_security_group_egress_rule.servers_https", "the firewall rule for it"),
    (f"module.{tier}.aws_lb_listener.main", "the load balancer that judges them"),
)] + [
    ("module.app.aws_autoscaling_group.main", "module.app.aws_iam_role_policy.secret", "permission to read the password"),
    ("module.web.aws_lb.main", "aws_internet_gateway.main", "the internet gateway"),
]


def graph():
    with tempfile.TemporaryDirectory() as folder:
        for file in HERE.glob("*.tf"):
            shutil.copy(file, folder)
        shutil.copytree(HERE / "tier", Path(folder) / "tier")
        # The real state bucket isn't needed to read the order.
        (Path(folder) / "backend_override.tf").write_text('terraform {\n  backend "local" {}\n}\n')
        cache = Path(tempfile.gettempdir()) / "tofu-plugins"
        cache.mkdir(exist_ok=True)
        env = os.environ | {"TF_PLUGIN_CACHE_DIR": str(cache), "TF_VAR_web_image": "a:1", "TF_VAR_app_image": "a:1",
                            "TF_VAR_certificate_arn": "arn:aws:acm:ap-southeast-2:123456789012:certificate/mock"}
        for command in (["init", "-input=false"], ["graph"]):
            run = subprocess.run(["tofu", *command], cwd=folder, env=env, capture_output=True, text=True)
            if run.returncode:
                sys.exit(run.stdout + run.stderr)
    return run.stdout


def main():
    after = {}
    for a, b in re.findall(r'"([^"]+)" -> "([^"]+)"', graph()):
        a, b = (re.sub(r"^\[root\] | \(expand\)$", "", x) for x in (a, b))
        after.setdefault(a, set()).add(b)

    def comes_after(start, wanted):
        seen, todo = set(), [start]
        while todo:
            node = todo.pop()
            if node == wanted:
                return True
            if node not in seen:
                seen.add(node)
                todo += after.get(node, ())
        return False

    wrong = 0
    for thing, before, why in NEEDS:
        if thing not in after:
            sys.exit(f"{thing} isn't in the graph")
        good = comes_after(thing, before)
        wrong += not good
        print(f"{'ok   ' if good else 'WRONG'} {thing} waits for {why}")
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
