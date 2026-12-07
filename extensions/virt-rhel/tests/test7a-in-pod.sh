#!/usr/bin/env bash
# Test 7a, run inside a pod on the demo cluster, from the extension's execution environment: SSH and
# an Ansible ping reach the guest on the Virt cluster through its API, as a job pod in aap would.
# The pod mounts the diagnostic identity's kubeconfig and the test SSH key from the secret test7a-virt.
set -euo pipefail
export KUBECONFIG=/run/test7a/kubeconfig
work=$(mktemp -d)
cp /run/test7a/ssh-key "$work/key" && chmod 600 "$work/key"
proxy='virtctl port-forward --stdio=true -n virt-rhel-test vm/rhel9-test 22'
ssh_opts=(-o "ProxyCommand=$proxy" -o StrictHostKeyChecking=accept-new -o "UserKnownHostsFile=$work/known_hosts" -o ConnectTimeout=30 -i "$work/key")

echo "virtctl: $(virtctl version --client 2>/dev/null | head -1)"
echo "Virt API as aiops-virt-diag: $(virtctl version 2>/dev/null | grep -i server | head -1 || echo unreachable)"
echo "SSH through the API:"
ssh "${ssh_opts[@]}" cloud-user@rhel9-test 'echo "  $(hostnamectl --static): $(cat /etc/redhat-release)"'

cat > "$work/inventory.yml" <<INV
virt_rhel_test:
  hosts:
    rhel9-test:
      ansible_user: cloud-user
      ansible_ssh_private_key_file: $work/key
      ansible_ssh_common_args: >-
        -o ProxyCommand="$proxy" -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$work/known_hosts
INV
echo "Ansible through the API:"
ANSIBLE_STDOUT_CALLBACK=minimal ansible -i "$work/inventory.yml" all -m ping
rm -rf "$work"
