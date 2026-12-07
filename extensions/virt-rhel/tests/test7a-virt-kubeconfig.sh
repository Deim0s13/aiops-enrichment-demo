#!/usr/bin/env bash
# Test 7a, step on the laptop: write a kubeconfig for the Virt cluster that authenticates as the
# diagnostic identity, aiops-virt-diag, with a token that expires in two hours. It keeps the TLS
# settings of the current context, which must be the Virt cluster.
# Run from the repository root, in the terminal whose KUBECONFIG points at the Virt cluster.
set -euo pipefail
out=/tmp/virt-diag.kubeconfig
server=$(oc whoami --show-server)
ca=$(oc config view --minify --raw -o jsonpath='{.clusters[0].cluster.certificate-authority-data}')
insecure=$(oc config view --minify --raw -o jsonpath='{.clusters[0].cluster.insecure-skip-tls-verify}')

oc apply -f extensions/virt-rhel/tests/test9-diag-access.yml >/dev/null
token=$(oc create token aiops-virt-diag -n virt-rhel-test --duration=2h)

rm -f "$out"
KUBECONFIG=$out oc config set-cluster virt --server="$server" >/dev/null
if [ -n "$ca" ]; then
  KUBECONFIG=$out oc config set clusters.virt.certificate-authority-data "$ca" >/dev/null
elif [ "$insecure" = "true" ]; then
  KUBECONFIG=$out oc config set-cluster virt --insecure-skip-tls-verify=true >/dev/null
fi
KUBECONFIG=$out oc config set-credentials aiops-virt-diag --token="$token" >/dev/null
KUBECONFIG=$out oc config set-context virt --cluster=virt --user=aiops-virt-diag --namespace=virt-rhel-test >/dev/null
KUBECONFIG=$out oc config use-context virt >/dev/null
chmod 600 "$out"

tls=none; [ -n "$ca" ] && tls="CA embedded"; [ "$insecure" = "true" ] && tls="insecure-skip-tls-verify"
echo "Wrote $out for $server (TLS: $tls)"
echo "As aiops-virt-diag: $(KUBECONFIG=$out oc get vmi rhel9-test -o jsonpath='{.metadata.name} is {.status.phase}')"
