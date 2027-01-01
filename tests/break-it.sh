#!/bin/bash
# Puts the old mistakes back one at a time. The tests must fail each time.
set -u
missed=0
try() {
  local what=$1 file=$2 from=$3 to=$4
  cp "$file" /tmp/original
  sed -i "s|$from|$to|" "$file"
  if cmp -s "$file" /tmp/original; then echo "NOTHING CHANGED  $what"; missed=1
  elif tofu test > /tmp/out 2>&1; then echo "MISSED  $what"; missed=1
  elif ! grep -q 'Test assertion failed' /tmp/out; then echo "BROKE, NOT CAUGHT  $what"; tail -15 /tmp/out; missed=1
  else echo "caught  $what"; fi
  cp /tmp/original "$file"
}
try "app tier on the internet"             tier/main.tf 'internal  *= !var.public' 'internal = false'
try "servers judged by the machine alone"  tier/main.tf 'health_check_type  *= "ELB"' 'health_check_type = "EC2"'
try "template sent without its values"     tier/main.tf 'base64encode(templatefile("${path.module}/start.sh.tftpl", {' 'base64encode(format("%s%.0s", file("${path.module}/start.sh.tftpl"), {'
try "database open to the internet"        database.tf  'publicly_accessible  *= false' 'publicly_accessible = true'
try "no backups worth having"              database.tf  'var.keep_database_safe ? 14 : 1' '1'
exit $missed
