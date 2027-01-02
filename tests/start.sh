#!/bin/bash
# Runs the servers' real start script in an Amazon Linux container. AWS, Docker and systemd are stand-ins.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'sudo rm -rf "$work"' EXIT

fill() { # file name, secret
  (cd "$work" && echo "base64encode(templatefile(\"$here/tier/start.sh.tftpl\", { image = \"example/app:1.0.0\", port = 8080, settings = { DB_HOST = \"db.internal\" }, secret_arn = \"$2\" }))" \
    | tofu console | tr -d '"' | base64 -d > "$1")
}
fill app.sh arn:aws:secretsmanager:ap-southeast-2:123456789012:secret:mock
fill web.sh ""
cp "$here/tests/start-inside.sh" "$work/"

wrong=0
for tier in app web; do
  docker run --rm --network none -v "$work:/test" public.ecr.aws/amazonlinux/amazonlinux:2023 bash /test/start-inside.sh "$tier" || wrong=1
done

# Would systemd accept the timer?
if [ -e "$work/units/app.timer" ]; then
  sudo sed -i 's|^ExecStart=.*|ExecStart=/bin/true|' "$work/units/app.service"
  said=$(systemd-analyze verify "$work/units/app.service" "$work/units/app.timer" 2>&1 | grep "$work" || true)
  if [ -z "$said" ]; then echo "ok    systemd accepts the timer"; else echo "WRONG systemd accepts the timer: $said"; wrong=1; fi
fi
exit $wrong
