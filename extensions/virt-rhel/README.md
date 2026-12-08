# Optional extension: RHEL on OpenShift Virtualization

This extension adds RHEL guests on OpenShift Virtualization, and Red Hat Lightspeed, to the AI incident enrichment demonstration. It runs on a second demo environment, reached from the demo cluster over the internet, and the core build never depends on it. What it builds and why is in [design.md](design.md); the connectivity tests that proved it can work are in [tests/](tests/README.md).

The build follows the core's rules ([AGENTS.md](../../AGENTS.md), [SECURITY.md](../../SECURITY.md)): Ansible for everything, what you bring in Vault with one AppRole per group, what the build generates kept in the clusters, and checks that act as each identity.

| Step | What | Status |
|---|---|---|
| 1 | A terminal for each cluster | |
| 2 | AppRoles for the extension's secret groups | |
| 3 | The Virt cluster's and Lightspeed's secrets in Vault | |
| 4 | The extension's execution environment | |
| 5 | X0, preflight | |
| 6 | X1, the Virt platform and the RHEL guests | Proved on 8 December 2026 |
| 7 | X2a, the core's phases 04 to 06 with the extension, and the CMDB | Built; to be proved |
| 8 | X2b and X3: the extension's AAP content, phase 07 with the extension, and connecting the two environments | Not built yet |

## What you need

- The core demonstration built, or at least its execution environment built on your laptop as `localhost/aiops-demo-ee:latest` and `:amd64` ([laptop setup](../../docs/laptop-setup.md), step 4), and Vault running.
- A Red Hat demo environment with OpenShift Virtualization, and a cluster administrator's login to it.
- A Red Hat organisation you administer, for Lightspeed. The no-cost Developer Subscription for Individuals gives you one; the associate organisation does not allow integrations (design, DD42). In it, an activation key: Inventory > System Configuration > Activation Keys. The same page shows the organisation ID.

Every command runs from the repository root.

## 1 A terminal for each cluster

`oc login` saves its login in a kubeconfig file, and every terminal shares the default one, so a login to one cluster replaces the other's. Give each cluster its own file, and set it in each new terminal before logging in:

```bash
export KUBECONFIG=$HOME/.kube/virt-rhel
```

Log in to the Virt cluster with the administrator login from its provisioning email, replacing API_URL; `oc` prompts for the password:

```bash
oc login -u admin API_URL
```

For the demo cluster, use `$HOME/.kube/aiops-demo` in another terminal in the same way.

## 2 AppRoles for the extension's secret groups

The extension reads two groups of its own from Vault, `virt` and `lightspeed`, each with its own AppRole. Running `00_secrets.yml` with the extension's inventory creates them. Issuing secret IDs revokes the earlier ones, so do this when you start a new environment anyway. It needs the root token:

```bash
read -rs VAULT_TOKEN && export VAULT_TOKEN
```

```bash
ansible-playbook playbooks/00_secrets.yml -i inventory/hosts.yml -i extensions/virt-rhel/inventory/hosts.yml -e vault_bootstrap_rotate_secret_id=true
```

```bash
source ~/.config/aiops-demo/approle.env
```

The core's own phases read the new `approle.env` as before.

## 3 The Virt cluster's and Lightspeed's secrets in Vault

Writing to Vault needs the root token in `VAULT_TOKEN`, as in step 2, and the `v` function:

```bash
v() { podman exec -i -e VAULT_TOKEN aiops-demo-vault vault "$@"; }
```

In the Virt cluster's terminal, run each command on its own. **For a new environment**, the API URL; this `put` replaces the whole `virt` entry, so always follow it with the next two lines:

```bash
oc whoami --show-server | tr -d '\n' | v kv put -mount=aiops-demo virt api_url=-
```

The cluster's CA bundle:

```bash
oc get cm kube-root-ca.crt -n default -o jsonpath='{.data.ca\.crt}' | v kv patch -mount=aiops-demo virt api_ca_cert=-
```

Your session token. **On a later day with the same environment**, log in again and run only this line:

```bash
oc whoami -t | tr -d '\n' | v kv patch -mount=aiops-demo virt api_token=-
```

Then Lightspeed's organisation ID and activation key, typed at the prompts. The key is not shown as you type. These work in zsh, the Mac's shell, and in bash:

```bash
printf 'Organisation ID: ' && read -r ORG && printf '%s' "$ORG" | v kv put -mount=aiops-demo lightspeed org_id=- && unset ORG
```

```bash
printf 'Activation key name: ' && read -rs KEY && echo && printf '%s' "$KEY" | v kv patch -mount=aiops-demo lightspeed activation_key=- && unset KEY
```

Check the names in both; this shows names only:

```bash
for g in virt lightspeed; do v kv get -format=json -mount=aiops-demo $g | python3 -c 'import json,sys; print(sorted(json.load(sys.stdin)["data"]["data"]))'; done
```

Then clear the root token:

```bash
unset VAULT_TOKEN
```

## 4 The extension's execution environment

The extension's playbooks need `virtctl` and the SSH client, to reach the guests through the Virt cluster's API (DD39). This playbook downloads `virtctl` from the Virt cluster itself, so the versions match, and builds the core image with both added: `localhost/aiops-demo-ee-virt:latest` for your laptop and `:amd64` for the cluster. It runs on the laptop, like the core's `07_execution_environment.yml`:

```bash
ansible-playbook extensions/virt-rhel/00_execution_environment.yml -i inventory/hosts.yml -i extensions/virt-rhel/inventory/hosts.yml
```

Rebuild it after rebuilding the core image, or when the Virt cluster's version changes.

## 5 X0, preflight

Checks the extension's secrets, that this is the extension's execution environment, and that the Virt cluster is ready: OpenShift Virtualization available, the RHEL 9 boot source ready, the instance type and preference there, one default storage class, and a token allowed to make the changes X1 makes. It changes nothing:

```bash
ansible-navigator run extensions/virt-rhel/00_preflight.yml --eei localhost/aiops-demo-ee-virt:latest -i inventory/hosts.yml -i extensions/virt-rhel/inventory/hosts.yml
```

## 6 X1, the Virt platform and the RHEL guests

```bash
ansible-navigator run extensions/virt-rhel/01_virt_platform.yml --eei localhost/aiops-demo-ee-virt:latest -i inventory/hosts.yml -i extensions/virt-rhel/inventory/hosts.yml
```

On the Virt cluster, it creates the namespace `acme-vms`, the three Virt cluster identities and their roles, user workload monitoring (added to the cluster's own monitoring configuration, never replacing it) and S7's alert rule. It generates the SSH keys once, and keeps them in the Secret `aiops-guest-keys`. Then it creates two RHEL 9 guests from the cluster's boot source:

- `acme-app-01`, which has `/var/log` on its own disk and runs the statements service
- `acme-batch-01`

Inside each guest, reached by SSH through the Virt cluster's API, it creates the guest accounts with their exact sudo rules and registers the guest with Lightspeed. On `acme-app-01`, it also installs YARA, ACME's signature and the scan settings.

The checks act as each identity:
- The diagnostic identity reads the guest's filesystems through the API but not the namespace's secrets.
- The remediation identity may only reach the guests.
- Each guest account tries what it may and may not run.

They also read the alert rule's health from the rule evaluator, and each guest's registration, service and signature from the guest itself.

A first run takes about 15 minutes, most of it cloning the root disks. A rerun changes nothing and checks again.

Do not run `insights-client --status` on a guest straight after it registers: before Lightspeed's inventory knows the host, it marks the host unregistered locally, and the daily upload stops (test 4).

## 7 X2a, the core's phases with the extension, and the CMDB

The core has a few settings, empty in its own inventory, that the extension fills (design, DD38): more configuration items, groups, catalogue entries, knowledge, vendor documentation and research sources. From now on, run every core phase with both inventories, or a core rerun leaves out what the extension added.

Phase 05 reads the knowledge from GitHub, so commit and push first. Then rerun X1, which now also labels S8's shipped alert at source (DD41) and changes nothing else:

```bash
ansible-navigator run extensions/virt-rhel/01_virt_platform.yml --eei localhost/aiops-demo-ee-virt:latest -i inventory/hosts.yml -i extensions/virt-rhel/inventory/hosts.yml
```

Phase 04 creates the three teams (ACME Linux Operations, ACME Virtualisation Platform and ACME Security Operations) and, for each guest, a Linux server and a virtual machine instance in their CMDB classes (DD43):

```bash
ansible-navigator run playbooks/04_servicenow.yml -i inventory/hosts.yml -i extensions/virt-rhel/inventory/hosts.yml
```

Phase 05 loads the S7 runbook and past resolution and the S9 containment runbook into the knowledge index, and serves the mirror of Red Hat's runbook for `VMCannotBeEvicted` (OI13):

```bash
ansible-navigator run playbooks/05_knowledge.yml -i inventory/hosts.yml -i extensions/virt-rhel/inventory/hosts.yml
```

Phase 06 adds the mirror to the enrichment service's research sources, for the VM instances only:

```bash
ansible-navigator run playbooks/06_enrichment.yml -i inventory/hosts.yml -i extensions/virt-rhel/inventory/hosts.yml
```

Then the extension's CMDB step adds what the Virt cluster and the guest agent report to each configuration item, as discovery would, relates each server to its instance, and reads it all back (OI15):

```bash
ansible-navigator run extensions/virt-rhel/02_cmdb.yml --eei localhost/aiops-demo-ee-virt:latest -i inventory/hosts.yml -i extensions/virt-rhel/inventory/hosts.yml
```

The knowledge pull request check runs only on changes under `knowledge/`. Add `"extensions/*/knowledge/**"` to the paths in `.github/workflows/knowledge.yml`, so a change to the extension's knowledge is checked too (OI18).
