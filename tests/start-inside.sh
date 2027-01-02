#!/bin/bash
# Called by start.sh, inside the container.
set -u
tier=$1 wrong=0
mkdir -p /fake /state /etc/systemd/system
export PATH=/fake:$PATH

cat > /fake/docker <<'F'
#!/bin/bash
case $1 in
  run)
    [ -e /state/docker_broken ] && exit 125
    [ -e /state/running ] && { echo "the name app is taken" >&2; exit 125; }
    while [ $# -gt 0 ]; do [ "$1" = --env-file ] && cp "$2" /state/env; shift; done
    touch /state/running; echo x >> /state/starts ;;
  rm) rm -f /state/running ;;
  inspect) [ -e /state/running ] ;;
esac
F
cat > /fake/aws <<'F'
#!/bin/bash
echo "$*" >> /state/aws_calls
[ -e /state/aws_down ] && exit 255
printf '{"username":"app_admin","password":"%s"}\n' "$(cat /state/password)"
F
printf '#!/bin/bash\nexit 0\n' > /fake/dnf
cat > /fake/systemctl <<'F'
#!/bin/bash
echo "$*" >> /state/systemctl
if [ "$*" = "start app.service" ]; then $(sed -n 's/^ExecStart=//p' /etc/systemd/system/app.service); fi
F
chmod +x /fake/*

check() { if eval "$2"; then echo "ok    $tier: $1"; else echo "WRONG $tier: $1"; wrong=1; fi; }
starts() { [ "$(cat /state/starts 2>/dev/null | wc -l)" = "$1" ]; }
# What the timer would run
tick() { local run; run=$(sed -n 's/^ExecStart=//p' /etc/systemd/system/app.service 2>/dev/null); [ -n "$run" ] && $run; }

echo 'first$1%wo#rd' > /state/password
bash "/test/$tier.sh" > /state/out 2>&1 || cat /state/out
check "the container starts" "starts 1"
check "it gets its settings" "grep -qx DB_HOST=db.internal /state/env"
check "nobody else on the server can read them" "[ -z \"\$(find /etc -name 'app*' -type f -perm /044 ! -path '*systemd*')\" ]"

if [ "$tier" = web ]; then
  check "no password is asked for" "[ ! -e /state/aws_calls ]"
  exit $wrong
fi

check "it gets the password exactly" "grep -qxF 'DB_PASSWORD=first\$1%wo#rd' /state/env"
check "the timer is switched on" "grep -q 'enable.*app.timer' /state/systemctl"
tick
check "nothing is restarted while the password is the same" "starts 1"
touch /state/aws_down; tick
check "the app keeps running when AWS doesn't answer" "starts 1 && [ -e /state/running ]"
rm /state/aws_down
echo second > /state/password; tick
check "a new password reaches the app" "starts 2 && grep -qx DB_PASSWORD=second /state/env && ! grep -q first /state/env"
echo third > /state/password; touch /state/docker_broken; tick
rm /state/docker_broken; tick
check "a start that failed is tried again" "starts 3 && grep -qx DB_PASSWORD=third /state/env"
rm /state/running; tick
check "a container that is gone comes back" "starts 4"
mkdir -p /test/units; cp /etc/systemd/system/app.* /test/units/ 2>/dev/null
exit $wrong
