# RHEL on OpenShift Virtualization: extension design

| | |
|---|---|
| **Version** | 0.4 draft |
| **Date** | December 2026 |
| **Extends** | [Implementation design](../../docs/implementation-design.md) v0.6 |
| **Status** | Draft for review. Every connectivity and fault test has passed ([section 9](#9-tests)); what remains open is in section 8 |

## 1 Purpose and scope

The demonstration so far enriches incidents for containerised services. Most banks also run a large estate of RHEL, and many are moving virtual machines onto OpenShift Virtualization. This extension shows the same enrichment, with no change to the enrichment service, across three more layers: a fault inside a RHEL guest, a fault in the virtualisation platform beneath it, and a security detection that Red Hat Lightspeed makes on the guest. Lightspeed also adds its view of the host to every RHEL incident's evidence.

The extension is optional. It runs on a second demo environment, an OpenShift cluster with OpenShift Virtualization, reached from the demo cluster over the internet. Everything it builds lives in `extensions/virt-rhel/`, and the core build, reset and verify never depend on it.

Vulnerability management is out of scope. Lightspeed's vulnerability data is handled at fleet level, per CVE and fix across many hosts, through risk prioritisation, patching and change: a different use case, with its own architecture, not incident enrichment.

## 2 Scenarios

| ID | Layer | Fault | Detected by | The work note | Story |
|---|---|---|---|---|---|
| S7 | RHEL guest | `/var/log` fills on `acme-app-01`, after debug logging was left on for the statements service | The extension's rule on the guest filesystem metrics the Virt cluster collects | Cites the runbook: reclaim space with the catalogued job, then revert the log level through a change. Names the change that turned debug logging on | Value, as S1, inside a VM: the documented fix and a level 2 job the on-call engineer launches |
| S8 | OpenShift Virtualization | `acme-batch-01` cannot be live migrated, because a data disk was added on storage only one node can attach, so it will block the next node drain or upgrade | The shipped alert `VMCannotBeEvicted` | No ACME runbook, so no next steps and no job. Researched fixes from Red Hat's public runbook for the alert, each cited and labelled as not approved by ACME | Trust, as S2, at the platform layer. The incident goes to the platform team, not the Linux team |
| S9 | Red Hat Lightspeed | A file matching an ACME threat signature appears on `acme-app-01`, and the next malware scan finds it | Lightspeed's malware detection, through the console's Event-Driven Ansible integration | The evidence of the match, and ACME's containment runbook: preserve, isolate on approval, escalate. No job | Security: a third kind of source, a per-host security incident routed to security operations, added as content |

S3, S5 and S6 need nothing new. S3's failure handling applies to every incident. Every note can be followed to its trace (S5). An S8 incident resolved with Knowledge ticked becomes an ACME resolution through the knowledge loop (S6), so the next S8 incident has a documented fix.

## 3 Decisions

These decisions continue the numbering of the implementation design's section 3, after DD37, which made the approved knowledge decide which job a documented fix calls for. The extension's runbooks list their jobs the same way: the S7 runbook lists `rhel-varlog-reclaim`, and the S8 and S9 knowledge lists none.

| ID | Decision | Rationale |
|---|---|---|
| DD38 | The extension is a separate, optional build in `extensions/virt-rhel/`: its own playbooks, roles, settings, knowledge, execution environment, Vault path (`virt-rhel/`) and checks. The core gains a few settings, empty by default, that the extension fills: extra configuration items, support groups, diagnostics, catalogue entries, knowledge folders and event streams. The extension supplies them as an extra inventory, `extensions/virt-rhel/inventory/`, and once it is enabled every core phase runs with that inventory too, so that a core rebuild keeps what the extension added. The hooks, all `demo_extension_` settings in the core's inventory: `service_map` (items carry a `kind`, which each diagnostic checks, and a CMDB `class`), `groups`, `catalogue`, `knowledge_dirs`, `vendor_docs`, `research_sources`, `raise_families`, `diagnostics` and `remediation_templates`. AAP objects that hold the extension's secrets (credentials, its event stream) are declared by the extension's own playbook; the core's settings only name its job templates | The core demo must keep working, and keep being rebuilt, without a second environment. Extending the core's own lists, rather than building beside them, means one workflow, one catalogue and one corpus, as a bank would have. Running core phases with the extra inventory is the price: a core run without it would remove the extension's content from AAP and ServiceNow |
| DD39 | AAP reaches the Virt cluster's API over the internet with time-limited service account tokens, and reaches guests through that API: SSH runs through `virtctl port-forward --stdio` as the proxy command, from the extension's execution environment, the core image with `virtctl` added (`execution-environment/Containerfile`). Each purpose has its own identity on both sides and its own SSH key, held in AAP credentials. On the Virt cluster, `aiops-virt-diag` may view the VMs' namespace, read guest information and port-forward to its guests; `aiops-virt-remediation` may only port-forward. In the guests, `aiops-diag` reads logs, disk use and file details, with sudo for named commands only; `aiops-remediation` may run only the catalogued job's commands; `aiops-scan` may run only the malware scan. The demo control has identities of its own, used for nothing else | Nothing new is exposed: no SSH route, load balancer or VPN, and the API already requires a token. Proved from the laptop (test 3) and from a pod in `aap` on the demo cluster (test 7a). Separate identities keep the read and act split of the core design (DD20, DD35) inside the guests as well as on the cluster, and keep the scheduled security control apart from both |
| DD40 | S7: `acme-app-01` keeps `/var/log` on its own disk, as a bank's standard RHEL build usually does, and runs a fictional statements service that logs to it. The demo control turns the service's debug logging on, as the change "Enable debug logging on acme-statements for a vendor case" did and nobody reverted, until `/var/log` is about 85% full. `AcmeGuestVarLogFilling` fires above 80% for two minutes, from `kubevirt_vmi_filesystem_used_bytes` and `_capacity_bytes` for `mount_point="/var/log"`, evaluated by user workload monitoring (test 8). A guest diagnostic reports the largest directories and files under `/var/log`, the journal's size, the log volume by unit and failed units. The catalogued job `rhel-varlog-reclaim` rotates and compresses the service's logs and vacuums the journal to a set size, and never deletes a live log. Reverting the log level is a configuration change, so the runbook sends it through change, and the job does not do it | A full log filesystem is one of the commonest RHEL incidents, and filling the root filesystem instead would cut off the SSH, guest agent and `rhc` the demonstration depends on. The guest agent reports filesystem use through the Virt cluster's own monitoring, so nothing is installed in the guest to detect it. Splitting the safe, repeatable reclaim from the configuration change keeps the catalogue to actions that cannot make things worse, and lets the changes diagnostic point to the real cause |
| DD41 | S8: `acme-batch-01` has a data disk on a ReadWriteOnce volume, so OpenShift Virtualization marks it not live migratable while its eviction strategy is still `LiveMigrate`, and the shipped alert `VMCannotBeEvicted` fires. The demo control hot-plugs the disk into the running VM, which fires the alert with no restart (test 10); the reset unplugs it. The platform Alertmanager routes alerts from the extension's namespace to the integration stand-in, through one route placed first that passes them on (test 7b). A virtual machine diagnostic reads, through the Virt cluster's API, the VM's status and conditions, eviction strategy, volumes with their storage class and access modes, node and recent events, and what the guest agent reports of its filesystems and operating system (test 9). A shipped alert carries none of ACME's labels, so the Virt cluster's platform monitoring adds them at source with an `AlertRelabelConfig` for this alert in `acme-vms` only: `service` (the VM instance's configuration item, the VM's name and `-vm`), `incident_family: vm-eviction` and `team`. The stand-in then handles it like any other alert, unchanged. Its `severity` stays `warning`, priority 3; the stand-in raises incidents only for critical alerts, so `vm-eviction` is in its list of families that raise at any severity, an integration rule like any other. ACME has no runbook for it, so the vendor documentation of DD29 gains a mirror of Red Hat's public runbook for the alert, the one its `runbook_url` annotation names, from the Apache 2.0 licensed `openshift/runbooks` repository, with its licence and attribution | A non-migratable VM looks healthy until a node drain or upgrade stalls, which makes it a real day-two lesson for teams new to OpenShift Virtualization. It uses a shipped alert rather than one we wrote, and Red Hat publishes a runbook for it, which makes the trust moment concrete with real vendor guidance. One route for one namespace keeps the change to the platform Alertmanager small, and existing routing is unchanged |
| DD42 | Lightspeed takes two parts, in an organisation the operator administers (a Developer Subscription for Individuals; the associate organisation grants no integration management). **Evidence for every RHEL incident:** a read-only Lightspeed diagnostic reads, for the host, when it last reported, its open Advisor findings, and its malware matches with each file's path, type and checksum. **S9:** the build installs YARA and an ACME threat signature, `ACME_Demo_Test_Implant`, in Lightspeed's folder for third-party rules (`/etc/insights-client/signatures`), beside Red Hat's own signatures. The demo control plants a harmless file carrying the signature's marker string, standing in for an intruder's implant, and a scan job runs the malware collector as `aiops-scan`, as a bank's weekly scan would. Lightspeed raises `detected-malware`, and the console's Event-Driven Ansible integration, configured for that event type only, sends it to an event stream on the demo cluster (test 11). The integration stand-in raises a priority 2 incident in category Security on the host's server, assigned to ACME Security Operations whatever the server's own support group, one per host and match. The documented fix is ACME's containment runbook, which lists no job. The reset removes the file and runs a clean scan; the detection repeats on every run (test 11) | Enrichment applies to incidents, and a malware match on a server is a per-host incident in any bank, owned by security operations, where Advisor findings and vulnerabilities are planned work handled at fleet level. Lightspeed gives no remediation advice for malware, so the fix comes from ACME's own runbook and containment stays a person's decision. The trigger is harmless and repeatable: ACME's own signature and marker, nothing resembling real malware, and Lightspeed's own test signature cannot be used because test scans are never reported. Banks add signatures from their own threat intelligence in the same way. The demo scans one folder for speed; a real scan covers the filesystem weekly. Many banks handle security incidents in ServiceNow Security Incident Response rather than incidents; the demo's developer instance has no such module, so an incident in category Security stands in for it. The console's ServiceNow integration is the alternative where a bank already runs Red Hat's ServiceNow application, and the enrichment trigger would work unchanged, because it keys on the incident |
| DD43 | Each guest appears in ServiceNow's CMDB as two related configuration items, following ServiceNow's model for virtual machines: a Linux server (`cmdb_ci_linux_server`, named after the hostname, with IP address, operating system and version, CPUs and memory, support group ACME Linux Operations) and a virtual machine instance (`cmdb_ci_vm_instance`, named after the VM and `-vm`, with the VM's UID as object ID, state, CPUs and memory, support group ACME Virtualisation Platform), joined by the standard "Virtualized by::Virtualizes" relationship with the server as parent. Phase 04 creates both from the service map; `02_cmdb.yml` adds what the Virt cluster's API and the guest agent report, as discovery would, and the relationship. The `-vm` suffix keeps names unique, so the stand-in's lookup by name finds one item, and fits the stand-in's rule for service labels. A bank with ServiceNow discovery would use a custom class extending the VM instance class, as Red Hat's published discovery pattern for OpenShift Virtualization does. Alerts about the guest (S7) go to the server's group; platform alerts (S8) to the instance's group; security detections (S9) to ACME Security Operations, on the server. The three groups qualify for enrichment | Each team owns what it can fix: the operating system, the platform, the security response. The relationship lets an engineer move from one record to the other, as they would in a bank's CMDB. Routing stays in the CMDB and the stand-in's rules, never in the model |

## 4 Components

| Component | Where | Role |
|---|---|---|
| Virt cluster | Second demo environment | OpenShift Virtualization, its API, and platform and user workload monitoring |
| `acme-app-01` | Virt cluster, namespace `acme-vms` | RHEL 9 guest with a separate `/var/log` disk, running the statements service; registered to Lightspeed with `rhc`, with YARA and the ACME signature |
| `acme-batch-01` | Virt cluster, namespace `acme-vms` | RHEL 9 guest that the demo control makes non-migratable |
| Alert rule and routing | Virt cluster | `AcmeGuestVarLogFilling` in `acme-vms`; one platform Alertmanager route for `acme-vms` to the integration stand-in's event stream |
| Lightspeed integration | Hybrid Cloud Console | `detected-malware` only, to a second EDA event stream |
| Diagnostics | AAP, demo cluster | Virtual machine (Virt API), guest (SSH through the API) and Lightspeed (console API), read-only |
| Jobs | AAP, demo cluster | `rhel-varlog-reclaim`, the catalogued job for S7, launched by the on-call engineer; *Security \| Malware scan*, the scheduled control |
| Execution environment | Demo cluster registry | `aiops-demo-ee-virt`: the core image with `virtctl`, for the extension's jobs only |
| Configuration items and groups | ServiceNow | A Linux server and a VM instance per guest; ACME Linux Operations, ACME Virtualisation Platform, ACME Security Operations |
| Knowledge | `extensions/virt-rhel/knowledge/` | The S7 runbook and a past resolution, and the S9 containment runbook. Deliberately none for S8 |
| Vendor documentation | Demo cluster | Red Hat's public runbook for `VMCannotBeEvicted`, beside MessageHub |

## 5 Flows

| From | To | Over | Carries |
|---|---|---|---|
| Virt cluster Alertmanager | Integration stand-in's event stream, demo cluster | HTTPS, Basic authentication | S7 and S8 alerts (test 7b) |
| Hybrid Cloud Console | Lightspeed event stream, demo cluster | HTTPS, the integration's secret token in `X-Insight-Token` | S9 detections. The console sends only to a publicly trusted certificate (tests 7c, 11) |
| AAP job pods | Virt cluster API, port 6443 | HTTPS, service account tokens | Diagnostics, and the SSH tunnel to guests (test 7a) |
| AAP job pods | Hybrid Cloud Console API | HTTPS, service account (OAuth client credentials) | The Lightspeed diagnostic, and the build's integration set-up |
| Guests | Red Hat | HTTPS | `rhc` registration, daily Lightspeed uploads and malware scan results |

ServiceNow, the enrichment service and the model see no new flows.

## 6 Secrets

As in the core (SECURITY.md), what the operator brings is in Vault, each group read with its own AppRole, and what the build generates stays in the clusters, so it disappears with the environment.

| Group or place | Holds |
|---|---|
| `aiops-demo/virt` in Vault | The Virt cluster's API URL, the operator's session token and the cluster's CA bundle |
| `aiops-demo/lightspeed` in Vault | The Lightspeed organisation ID and activation key; later, two console service accounts' client IDs and secrets, one that may only view Inventory, Advisor and malware detection, for the diagnostic, and one with Notifications administrator, used only by the build to configure the integration |
| Generated, on the Virt cluster | The guest accounts' and the build's SSH keys, in the Secret `aiops-guest-keys` in `acme-vms`, which no extension identity may read |
| Generated, when used | Ten-minute tokens for the Virt cluster identities in the checks; seven-day tokens for AAP's credentials (X2), as in the core |

None is in the repository. The extension's inventory adds its groups to the core's list of secrets (`demo_extension_secrets`), so `playbooks/00_secrets.yml`, run with that inventory, creates their AppRoles.

## 7 Build, reset and verify

The playbooks sit in `extensions/virt-rhel/`, beside their roles in `extensions/virt-rhel/roles/`, and run with both inventories: `-i inventory/hosts.yml -i extensions/virt-rhel/inventory/hosts.yml`. All but the first run in the extension's own execution environment.

| Step | Playbook | Does |
|---|---|---|
| | `00_execution_environment.yml` | On the laptop: downloads virtctl from the Virt cluster and builds the extension's execution environment for the laptop and the cluster |
| X0 | `00_preflight.yml` | Checks the Vault entries, the execution environment and the Virt cluster, changing nothing |
| X1 | `01_virt_platform.yml` | Namespace, identities, VMs and their accounts, the statements service, registration, YARA and the ACME signature, the alert rule. Turns on user workload monitoring by adding `enableUserWorkload: true` to the cluster's existing monitoring configuration, never by replacing it: the environment's configuration places monitoring on its infra nodes. The Alertmanager route, which needs the demo cluster's event stream, comes with X3 |
| X2a | Core phases 04, 05 and 06 with the extension's inventory, then `02_cmdb.yml` | Phase 04: the three groups and the four configuration items in their classes. Phase 05: the S7 and S9 knowledge, and the mirror of Red Hat's runbook. Phase 06: the research source. `02_cmdb.yml`: the discovered fields and the relationships, read back (OI15). Rerun X1 first for the alert relabel |
| X2b | The extension's AAP playbook, then core phase 07 with the extension's inventory | The extension's execution environment, credentials, diagnostics (virtual machine, guest, Lightspeed), `rhel-varlog-reclaim`, the scan job, the demo controls and the Lightspeed event stream; then the workflow's extra diagnostics, the job's link and the raise family. The core's execution environment is rebuilt for the stand-in's and the evidence role's new options |
| X3 | `03_connect.yml` | Connects the two environments: the Virt cluster's Alertmanager route to the integration stand-in's event stream, and the console's integration and behaviour group, through its API (OI14) |
| | `verify.yml` | V11 to V13: S7 to S9 as phase 08 proves S1 and S4, then each fault put right |
| | `reset.yml` | Re-arms S7 to S9, closes their incidents, and leaves the core's reset untouched |

## 8 Open items

| ID | Item | Needed by |
|---|---|---|
| OI12 | Resolved: S9 is a malware detection on ACME's own signature, not an Advisor finding. The test guest had no Advisor findings, and a per-host incident per finding or vulnerability is not how a bank works (DD42) | |
| OI13 | Resolved: the `openshift/runbooks` repository is Apache 2.0 licensed. The mirror (`vendor-docs/openshift-runbooks/`) keeps the licence, names its source and commit (879f9be, 9 November 2026) and changes no text | |
| OI14 | Resolved: the console is configured through its API (DD42, section 6). Confirm that a console service account can hold Notifications administrator, and the viewer roles for Inventory, Advisor and malware detection | X3 |
| OI15 | Resolved: guests appear as Linux servers, with VM instances beside them (DD43). `02_cmdb.yml` reads every field and relationship back, which confirms both classes and the relationship on the developer instance | X2a |
| OI16 | Knowledge is retrieved by configuration item and major version, so the S7 and S9 runbooks are written for `acme-app-01` on RHEL 9.x, and the guest diagnostic publishes the RHEL version. Fleet-wide RHEL runbooks would need the core to map a server to a class of service; not needed for the demonstration | Later |
| OI17 | The Lightspeed diagnostic needs the console service accounts and the malware detection API's schema for a host's matches (file path, type, checksum), which could not be read from the build environment. Verify both before the diagnostic is built | X2b |
| OI18 | The knowledge pull request check (`.github/workflows/knowledge.yml`) runs on changes under `knowledge/`; add `extensions/*/knowledge/**` to its paths. `tools/knowledge/check.py` already checks the extension's folder | X2a |

## 9 Tests

All passed on 7 and 8 December 2026. The files are in [tests/](tests/README.md).

| Test | Proved |
|---|---|
| 1 to 6 | OpenShift Virtualization 4.19 is healthy with a RHEL 9 boot source; a RHEL 9.9 guest boots; SSH and Ansible reach it through the cluster's API; the guest registers with `rhc` and reports to Lightspeed; pods reach the internet; the operator's own organisation offers the Event-Driven Ansible integration. Running `insights-client --status` straight after registering marks the host unregistered, so the build checks the inventory API instead |
| 7a | From a pod in `aap` on the demo cluster, on the extension's image (`virtctl` 1.5.3, matching the cluster), SSH and an Ansible ping reach the guest through the Virt cluster's API as `aiops-virt-diag`. The pod must start through the image's entrypoint, as AAP's job pods do, or SSH refuses to run. The extension's inventory sets `ansible_python_interpreter` for the guests |
| 7b | One route in the Virt cluster's platform Alertmanager sends `VMCannotBeEvicted` to a Basic event stream on the demo cluster. The alert carries the VM's `name`, `namespace` and `node`, `severity: warning`, and a `runbook_url` annotation |
| 7c | The console's test notification reaches a Token event stream (header `X-Insight-Token`) on the demo cluster through its public certificate. The wrapper carries `bundle`, `application`, `event_type`, `org_id`, `context` and `events[].payload` |
| 8 | A rule in our own namespace fires on the platform's `kubevirt_vmi_filesystem_*` metrics, once user workload monitoring is on |
| 9 | `aiops-virt-diag` reads a guest's filesystems and OS details through the API, with no SSH, and is refused secrets and other namespaces |
| 10 | Hot-plugging a ReadWriteOnce disk makes a running VM not live migratable (`DisksNotLiveMigratable`) and fires `VMCannotBeEvicted`, with no restart |
| 11 | Lightspeed's own test signature is never reported, but a scan matching ACME's signature in `/etc/insights-client/signatures` raises `detected-malware` (bundle `rhel`, application `malware-detection`), which reaches the event stream. The payload names the host (`context.display_name`, `inventory_id`) and `matched_rules`, not the file, which the Lightspeed diagnostic reads. Removing the file, scanning clean and planting it again raises the event again |
