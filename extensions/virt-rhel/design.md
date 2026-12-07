# RHEL on OpenShift Virtualization: extension design

| | |
|---|---|
| **Version** | 0.1 draft |
| **Date** | December 2026 |
| **Extends** | [Implementation design](../../docs/implementation-design.md) v0.6 |
| **Status** | Draft for review. Every test has passed ([tests](tests/README.md)): the Virt cluster alone (1 to 6, 8 to 10) and with the demo cluster (7a to 7c). What remains open is in section 8 |

## 1 Purpose and scope

The demonstration so far enriches incidents for containerised services. Most banks also run a large estate of RHEL, and many are moving virtual machines onto OpenShift Virtualization. This extension shows the same enrichment, with no change to the enrichment service, across three more layers: a fault inside a RHEL guest, a fault in the virtualisation platform beneath it, and a risk that Red Hat Lightspeed finds on the guest.

The extension is optional. It runs on a second demo environment, an OpenShift cluster with OpenShift Virtualization, reached from the demo cluster over the internet. Everything it builds lives in `extensions/virt-rhel/`, and the core build, reset and verify never depend on it.

The first tests (7 December 2026) proved the prerequisites on the Virt cluster alone: OpenShift Virtualization 4.19 is healthy with a RHEL 9 boot source, a RHEL 9.9 guest boots, SSH and Ansible reach the guest through the cluster's API, the guest and the cluster reach Red Hat over HTTPS, and the guest reports to Lightspeed in an organisation whose administrator can create the Event-Driven Ansible integration. The second round (tests 8 to 10) proved both cluster-side faults: a rule in our own namespace fires on the guest filesystem metrics, a read-only identity reads guest filesystems and OS details through the API, and hot-plugging a ReadWriteOnce disk makes a running VM not live migratable and fires `VMCannotBeEvicted`, with no restart.

## 2 Scenarios

| ID | Layer | Fault | Detected by | The work note | Story |
|---|---|---|---|---|---|
| S7 | RHEL guest | `/var/log` fills on `acme-app-01`, after debug logging was left on for the statements service | The extension's rule on the guest filesystem metrics the Virt cluster collects | Cites the runbook: reclaim space with the catalogued job, then revert the log level through a change. Names the change that turned debug logging on | Value, as S1, inside a VM: the documented fix and a level 2 job the on-call engineer launches |
| S8 | OpenShift Virtualization | `acme-batch-01` cannot be live migrated, because a data disk was added on storage only one node can attach, so it will block the next node drain or upgrade | The shipped alert `VMCannotBeEvicted` | No ACME runbook, so no next steps and no job. Researched fixes from Red Hat's public runbook for the alert, each cited and labelled as not approved by ACME | Trust, as S2, at the platform layer. The incident goes to the platform team, not the Linux team |
| S9 | Red Hat Lightspeed | Advisor finds a risk on `acme-app-01` at important or critical | Lightspeed's Event-Driven Ansible integration | The runbook's fix, with Lightspeed's own recommendation and remediation linked as advice | Scaling, as S4: a third kind of event source, added as content |

S3, S5 and S6 need nothing new. S3's failure handling applies to every incident. Every note can be followed to its trace (S5). An S8 incident resolved with Knowledge ticked becomes an ACME resolution through the knowledge loop (S6), so the next S8 incident has a documented fix.

## 3 Decisions

These decisions continue the numbering of the implementation design's section 3, after DD37, which made the approved knowledge decide which job a documented fix calls for. The extension's runbooks list their jobs the same way: the S7 runbook lists `rhel-varlog-reclaim`, and the S8 and S9 knowledge lists none.

| ID | Decision | Rationale |
|---|---|---|
| DD38 | The extension is a separate, optional build in `extensions/virt-rhel/`: its own playbooks, roles, settings, knowledge, Vault path (`virt-rhel/`) and checks. The core gains a few settings, empty by default, that the extension fills: extra configuration items, support groups, diagnostics, catalogue entries, knowledge folders and event streams. The extension supplies them as an extra inventory, `extensions/virt-rhel/inventory/`, and once it is enabled every core phase runs with that inventory too, so that a core rebuild keeps what the extension added | The core demo must keep working, and keep being rebuilt, without a second environment. Extending the core's own lists, rather than building beside them, means one workflow, one catalogue and one corpus, as a bank would have. Running core phases with the extra inventory is the price: a core run without it would remove the extension's content from AAP and ServiceNow |
| DD39 | AAP reaches the Virt cluster's API over the internet with time-limited service account tokens, and reaches guests through that API: SSH runs through `virtctl port-forward --stdio` as the proxy command, from the execution environment, which gains `virtctl`. Diagnostics and remediation use separate identities on both sides. On the Virt cluster, `aiops-virt-diag` may view the VMs' namespace and read guest information, and port-forward to its guests; `aiops-virt-remediation` may only port-forward. In the guests, `aiops-diag` reads logs and disk use, with sudo for named commands only; `aiops-remediation` may run only the catalogued job's commands. Each has its own SSH key, held in AAP credentials | Nothing new is exposed: no SSH route, load balancer or VPN, and the API already requires a token. Tested from the laptop (test 3); from an AAP job pod is still to prove (test 7). Separate identities keep the read and act split of the core design (DD20, DD35) inside the guests as well as on the cluster |
| DD40 | S7: `acme-app-01` keeps `/var/log` on its own disk, as a bank's standard RHEL build usually does, and runs a fictional statements service that logs to it. The demo control turns the service's debug logging on, as the change "Enable debug logging on acme-statements for a vendor case" did and nobody reverted, until `/var/log` is about 85% full. `AcmeGuestVarLogFilling` fires above 80% for two minutes, from `kubevirt_vmi_filesystem_used_bytes` and `_capacity_bytes` for `mount_point="/var/log"`, evaluated by user workload monitoring (test 8). A guest diagnostic reports the largest directories and files under `/var/log`, the journal's size, the log volume by unit and failed units. The catalogued job `rhel-varlog-reclaim` rotates and compresses the service's logs and vacuums the journal to a set size, and never deletes a live log. Reverting the log level is a configuration change, so the runbook sends it through change, and the job does not do it | A full log filesystem is one of the commonest RHEL incidents, and filling the root filesystem instead would cut off the SSH, guest agent and `rhc` the demonstration depends on. The guest agent reports filesystem use through the Virt cluster's own monitoring, so nothing is installed in the guest to detect it. Splitting the safe, repeatable reclaim from the configuration change keeps the catalogue to actions that cannot make things worse, and lets the changes diagnostic point to the real cause |
| DD41 | S8: `acme-batch-01` has a data disk on a ReadWriteOnce volume, so OpenShift Virtualization marks it not live migratable while its eviction strategy is still `LiveMigrate`, and the shipped alert `VMCannotBeEvicted` fires. The demo control hot-plugs the disk into the running VM, which fires the alert with no restart (test 10); the reset unplugs it. The platform Alertmanager routes that alert, for the extension's namespace only, to the integration stand-in. A virtual machine diagnostic reads, through the Virt cluster's API, the VM's status and conditions, eviction strategy, volumes with their storage class and access modes, node and recent events, and what the guest agent reports of its filesystems and operating system (test 9). The incident goes to ACME Virtualisation Platform. A shipped alert carries none of ACME's labels, so the integration stand-in finds the VM's configuration item from its `namespace` and `name` labels, and sets the priority from its `severity` (`warning`). ACME has no runbook for it, so the vendor documentation of DD29 gains a mirror of Red Hat's public runbook for the alert, the one its `runbook_url` annotation names, from the Apache 2.0 licensed `openshift/runbooks` repository, with its licence and attribution | A non-migratable VM looks healthy until a node drain or upgrade stalls, which makes it a real day-two lesson for teams new to OpenShift Virtualization. It uses a shipped alert rather than one we wrote, and Red Hat publishes a runbook for it, which makes the trust moment concrete with real vendor guidance. Routing only this alert for one namespace keeps the change to the platform Alertmanager small |
| DD42 | S9: Lightspeed findings reach EDA through the Hybrid Cloud Console's Event-Driven Ansible integration, in an organisation the operator administers (a Developer Subscription for Individuals; the associate organisation grants no integration management). A behaviour group sends Advisor's new recommendations to an EDA event stream on the demo cluster. The integration stand-in raises an incident at priority 4, which pages nobody, only for recommendations at important or critical risk, one per host and recommendation, for ACME Linux Platform. A read-only Lightspeed diagnostic adds a host's open recommendations to the evidence of every RHEL incident, using a console service account that may only view Advisor and Inventory. Lightspeed's remediation playbooks stay advice: the note links to them and never offers them as a job | It adds a third kind of source with no change to the enrichment service, which is S9's point. A risk finding is not an outage, so it must not page; a bank might raise a problem or a task instead, and the priority is the demo's stand-in for that choice. The console's ServiceNow integration is the alternative where a bank already runs Red Hat's ServiceNow application; the trigger would then work unchanged, because it keys on the incident. The EDA path keeps one integration point for every source and needs no application on the ServiceNow instance. A generated playbook is not a reviewed, catalogued job, so it cannot be one at level 2 |

## 4 Components

| Component | Where | Role |
|---|---|---|
| Virt cluster | Second demo environment | OpenShift Virtualization, its API, and platform and user workload monitoring |
| `acme-app-01` | Virt cluster, namespace `acme-vms` | RHEL 9 guest with a separate `/var/log` disk, running the statements service; registered to Lightspeed with `rhc` |
| `acme-batch-01` | Virt cluster, namespace `acme-vms` | RHEL 9 guest that the demo control makes non-migratable |
| Alert rule and routing | Virt cluster | `AcmeGuestVarLogFilling` in `acme-vms`; both alerts routed to the integration stand-in's event stream with its credentials |
| Lightspeed integration | Hybrid Cloud Console | Advisor's new recommendations to a second EDA event stream |
| Diagnostics | AAP, demo cluster | Virtual machine (Virt API), guest (SSH through the API) and Lightspeed (console API), read-only |
| `rhel-varlog-reclaim` | AAP, demo cluster | The catalogued job for S7, launched by the on-call engineer |
| Knowledge | `extensions/virt-rhel/knowledge/` | The S7 runbook and a past resolution, and the S9 runbook. Deliberately none for S8 |
| Vendor documentation | Demo cluster | Red Hat's public runbook for `VMCannotBeEvicted`, beside MessageHub |

## 5 Flows

| From | To | Over | Carries |
|---|---|---|---|
| Virt cluster Alertmanager | Integration stand-in's event stream, demo cluster | HTTPS, Basic authentication | S7 and S8 alerts |
| Hybrid Cloud Console | Lightspeed event stream, demo cluster | HTTPS, the integration's secret token | S9 findings. The console sends only to a publicly trusted certificate |
| AAP job pods | Virt cluster API, port 6443 | HTTPS, service account tokens | Diagnostics, and the SSH tunnel to guests |
| AAP job pods | Hybrid Cloud Console API | HTTPS, service account (OAuth client credentials) | The Lightspeed diagnostic |
| Guests | Red Hat | HTTPS | `rhc` registration and daily Lightspeed uploads |

ServiceNow, the enrichment service and the model see no new flows.

## 6 Secrets

Under `virt-rhel/` in the operator's Vault: the Virt cluster's API address and CA, and a build token; the Lightspeed organisation ID and activation key; the console service account's client ID and secret. Generated by the build and kept in Vault: the two Virt cluster tokens (7 days, as in the core), the guest accounts' SSH keys, and the Lightspeed event stream's token. None is in the repository.

## 7 Build, reset and verify

| Step | Playbook | Does |
|---|---|---|
| X0 | `extensions/virt-rhel/playbooks/00_preflight.yml` | Checks the Vault entries, both clusters and the console |
| X1 | `01_virt_platform.yml` | Namespace, identities, VMs and their accounts, the statements service, registration, the alert rule and routing. Turns on user workload monitoring by adding `enableUserWorkload: true` to the cluster's existing monitoring configuration, never by replacing it: the environment's configuration places monitoring on its infra nodes |
| X2 | Core phases 04, 05, 07 and 08, with the extension's inventory | Configuration items and groups, knowledge, diagnostics, the job and credentials, the event stream |
| X3 | `03_lightspeed.yml` | The console's integration and behaviour group, through its API if the service account's roles allow, otherwise a documented manual step |
| | `verify.yml` | V11 to V13: S7 to S9 as phase 08 proves S1 and S4, then each fault put right |
| | `reset.yml` | Re-arms S7 and S8, closes their incidents, and leaves the core's reset untouched |

## 8 Open items

| ID | Item | Needed by |
|---|---|---|
| OI12 | Choose S9's Advisor recommendation from what Lightspeed actually reports for the test guest: one that a configuration change raises and reverts, at important or critical risk | Knowledge for S9 |
| OI13 | ~~Confirm Red Hat's runbook for `VMCannotBeEvicted` may be mirrored~~ The `openshift/runbooks` repository is Apache 2.0 licensed: the mirror keeps the licence and names its source. Check the repository's LICENSE file when the mirror is built | Vendor documentation |
| OI14 | Decide whether the console's integration and behaviour group are configured through its API or by hand | X3 |
| OI15 | Decide the ServiceNow class for VM configuration items, and whether the guests also appear as servers | X2 |

## 9 Still to prove

Tests 8 to 10 passed on 7 December 2026, and test 7 on 8 December, with both clusters.

| Test | Proves | Needs |
|---|---|---|
| 8 | ~~A user workload rule can use the platform's `kubevirt_vmi_filesystem_*` metrics, and fires~~ Passed | Virt cluster |
| 9 | ~~`aiops-virt-diag` can read a VM's guest filesystems and OS information through the API, with no SSH, and is refused secrets and other namespaces~~ Passed | Virt cluster |
| 10 | ~~A ReadWriteOnce data disk makes a VM not live migratable and fires `VMCannotBeEvicted`, and whether adding the disk needs a restart~~ Passed: hot-plugging it is enough | Virt cluster |
| 7a | ~~SSH from an AAP job pod through the tunnel, with `virtctl` in the execution environment~~ Passed (2026-12-08): from a pod in `aap` on the demo cluster, running the extension's image (`execution-environment/Containerfile`: the core image with `virtctl` 1.5.3 from the Virt cluster), SSH and an Ansible ping reached the guest through the Virt cluster's API as `aiops-virt-diag`. The pod must start through the image's entrypoint, as AAP's job pods do, or SSH refuses to run without a user entry. The extension's inventory sets `ansible_python_interpreter` for the guests | Both |
| 7b | ~~An alert from the Virt cluster reaches EDA~~ Passed (2026-12-08): one route in the Virt cluster's platform Alertmanager, first and passing alerts on, sent `VMCannotBeEvicted` for `virt-rhel-test` to a Basic event stream on the demo cluster. The alert carries the VM's `name`, `namespace` and `node`, `severity: warning`, and a `runbook_url` annotation naming Red Hat's runbook. Reaching the integration stand-in itself is part of the build | Both |
| 7c | ~~A console notification reaches EDA through a publicly trusted certificate~~ Passed (2026-12-08): the console's test notification reached a Token event stream (header `X-Insight-Token`) on the demo cluster. Its wrapper carries `bundle`, `application`, `event_type`, `org_id`, `severity`, `context` and `events[].payload`. A real Advisor event, for the rule's fields, is still to arrive | Both, and the console |
