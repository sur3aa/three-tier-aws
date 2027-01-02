#!/bin/bash
# Makes mistakes on purpose, one at a time. The tests must notice each of them.
set -u
missed=0 total=0
tests() {
  tofu test -no-color || return 1
  # Only the start script's own test can notice a mistake in the start script.
  if [ "$1" = tier/start.sh.tftpl ]; then bash tests/start.sh; else python3 tests/order.py; fi
}
try() {
  local what=$1 file=$2 from=$3 to=$4
  total=$((total + 1))
  cp "$file" /tmp/original
  sed -i "s~$from~$to~" "$file"
  if cmp -s "$file" /tmp/original; then echo "NOTHING CHANGED  $what"; missed=1
  elif tests "$file" > /tmp/out 2>&1; then echo "MISSED  $what"; missed=1
  elif ! grep -qE 'Test assertion failed|Missing expected failure|^WRONG' /tmp/out; then echo "BROKE, NOT CAUGHT  $what"; tail -15 /tmp/out; missed=1
  else echo "caught  $what"; fi
  cp /tmp/original "$file"
}
try "app tier on the internet"                tier/main.tf 'internal  *= !var.public' 'internal = false'
try "servers judged by the machine alone"     tier/main.tf 'health_check_type  *= "ELB"' 'health_check_type = "EC2"'
try "settings not filled in"                  tier/start.sh.tftpl '^[$]{key}=[$]{value}' '$${key}=$${value}'
try "database open to the internet"           database.tf 'publicly_accessible  *= false' 'publicly_accessible = true'
try "no backups worth having"                 database.tf 'var.keep_database_safe ? 14 : 1' '1'

try "web servers start before the way out"    main.tf 'server_subnets  = local.private_subnets' 'server_subnets = [for s in aws_subnet.private : s.id]'
try "app servers start before the way out"    main.tf 'server_subnets = local.private_subnets' 'server_subnets = [for s in aws_subnet.private : s.id]'
try "load balancer before the internet"       main.tf 'lb_subnets      = local.public_subnets' 'lb_subnets = [for s in aws_subnet.public : s.id]'
try "servers start before they may read"      tier/main.tf '^    aws_iam_role_policy.secret,' ''
try "servers start before the firewall rule"  tier/main.tf '^    aws_vpc_security_group_egress_rule.servers_https,' ''

try "the same zone twice"                     variables.tf 'length(distinct(var.zones)) == length(var.zones)' 'length(distinct(var.zones)) >= 2'
try "zones from any region"                   variables.tf '"^${var.region}\[a-f\]$"' '"[a-f]$"'
try "a certificate from any region"           variables.tf 'acm:${var.region}:' 'acm:'
try "two hyphens in a row"                    variables.tf '(-\[a-z0-9\]+)\*' '[a-z0-9-]*[a-z0-9]'
try "a hyphen at the end"                     variables.tf '(-\[a-z0-9\]+)\*' '(-[a-z0-9]+)*-?'
try "an Arm server with an x86 image"         variables.tf '\[0-9\]+g\[a-z\]' '[0-9]+nothing[a-z]'
try "subnets numbered by their place"         network.tf 'index(\["a", "b", "c", "d", "e", "f"\], substr(zone, -1, 1))' 'index(var.zones, zone)'

try "servers may read every parameter"        tier/main.tf '"ssm:UpdateInstanceInformation"' '"ssm:*"'
try "the timer is never switched on"          tier/start.sh.tftpl '^systemctl enable --now app.timer' ''
try "a new password is ignored"               tier/start.sh.tftpl '\[ "$(cat /etc/app.env.new)" = "$(cat /etc/app.env 2> /dev/null)" \] \&\&' ''
try "the app restarts every minute"           tier/start.sh.tftpl '^if \[ .*then$' 'if false; then'
try "the old container is in the way"         tier/start.sh.tftpl '^docker rm .*' ''
try "AWS not answering stops the app"         tier/start.sh.tftpl '^cp /etc/app.settings' 'docker rm -f app; cp /etc/app.settings'
try "anyone on the server can read it"        tier/start.sh.tftpl '^umask 077' 'umask 022'
try "systemd can't read the timer"            tier/start.sh.tftpl 'OnCalendar=minutely' 'OnCalendar=every minute'
echo "$total mistakes made"
exit $missed
