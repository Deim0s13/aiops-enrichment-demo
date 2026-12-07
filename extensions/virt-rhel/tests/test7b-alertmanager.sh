#!/usr/bin/env bash
# Test 7b: the Virt cluster's platform Alertmanager sends alerts from virt-rhel-test to a temporary
# EDA event stream on the demo cluster, over the internet with Basic authentication. User workload
# alerts reach the platform Alertmanager too, so one route covers our own rules and shipped ones such
# as VMCannotBeEvicted. The route is added first, with continue, so existing routing is unchanged.
#
#   bash extensions/virt-rhel/tests/test7b-alertmanager.sh add       asks for the stream's URL and login
#   bash extensions/virt-rhel/tests/test7b-alertmanager.sh restore   puts the saved configuration back
#
# Run in the Virt tab, from the repository root, with the venv active (it needs PyYAML).
set -euo pipefail
ns=openshift-monitoring
backup=/tmp/alertmanager-main-backup.yaml
new=/tmp/alertmanager-main-test7b.yaml

case "${1:-}" in
add)
  read -r -p "Event stream URL: " url
  read -r -p "Event stream username: " user
  read -r -s -p "Event stream password: " pass; echo
  oc get secret alertmanager-main -n "$ns" -o jsonpath='{.data.alertmanager\.yaml}' | base64 -d > "$backup"
  [ -s "$backup" ] || { echo "Could not read the current Alertmanager configuration; nothing changed"; exit 1; }
  if grep -q test7b-eda "$backup"; then echo "The test route is already there; run restore first"; exit 1; fi
  URL="$url" STREAM_USER="$user" STREAM_PASSWORD="$pass" python3 - "$backup" "$new" <<'PY'
import os
import sys

import yaml

cfg = yaml.safe_load(open(sys.argv[1])) or {}
cfg.setdefault("receivers", []).append({
    "name": "test7b-eda",
    "webhook_configs": [{
        "url": os.environ["URL"],
        "send_resolved": True,
        "http_config": {"basic_auth": {"username": os.environ["STREAM_USER"],
                                       "password": os.environ["STREAM_PASSWORD"]}},
    }],
})
cfg.setdefault("route", {}).setdefault("routes", []).insert(0, {
    "receiver": "test7b-eda",
    "matchers": ['namespace="virt-rhel-test"'],
    "group_wait": "10s",
    "continue": True,
})
with open(sys.argv[2], "w") as out:
    yaml.safe_dump(cfg, out, sort_keys=False)
PY
  oc set data secret/alertmanager-main -n "$ns" --from-file=alertmanager.yaml="$new" >/dev/null
  rm -f "$new"
  echo "Added receiver test7b-eda for alerts from virt-rhel-test. The original is saved in $backup"
  ;;
restore)
  [ -s "$backup" ] || { echo "No saved configuration at $backup; nothing changed"; exit 1; }
  oc set data secret/alertmanager-main -n "$ns" --from-file=alertmanager.yaml="$backup" >/dev/null
  echo "Restored the Alertmanager configuration from $backup"
  ;;
*)
  echo "usage: $0 add|restore"; exit 2
  ;;
esac
