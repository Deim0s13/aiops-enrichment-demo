# Virt cluster connectivity tests

These files support the tests for the optional RHEL on OpenShift Virtualization extension ([design](../design.md)). They need only the Virt cluster, not the AI incident enrichment demo, and nothing in the core build uses them.

| Test | What it proves | Uses |
|---|---|---|
| 1 | OpenShift Virtualization is healthy and has a RHEL 9 boot source | `oc` |
| 2 | Our RHEL 9 VM boots and its console opens | `rhel9-test-vm.yml`, `virtctl` |
| 3 | SSH and Ansible reach the guest through the cluster's API, with no new exposure | `inventory.yml` |
| 4 | The guest reaches console.redhat.com and registers to our account with `rhc` | the guest's shell |
| 5 | Pods on the Virt cluster reach the internet over HTTPS, as its Alertmanager will need | `oc run` |
| 6 | Our Hybrid Cloud Console account can create an Event-Driven Ansible integration | the console |
| 7a | SSH and an Ansible ping reach the guest from a pod in `aap` on the demo cluster, through the Virt cluster's API, as the diagnostic identity, from the extension's execution environment | `test7a-virt-kubeconfig.sh`, `test7a-pod.yml`, `test7a-in-pod.sh`, `../execution-environment/Containerfile` |
| 7b | An alert from `virt-rhel-test` reaches an EDA event stream on the demo cluster from the Virt cluster's platform Alertmanager, with Basic authentication | `test7b-alertmanager.sh add`, then `restore`; a temporary Basic event stream in test mode; test 10's disk to fire `VMCannotBeEvicted` |
| 7c | A Hybrid Cloud Console notification reaches an EDA event stream on the demo cluster, through its public certificate | a temporary Token event stream in test mode, header `X-Insight-Token`, and the console's Event-Driven Ansible integration |
| 8 | A rule in our namespace can use the guest filesystem metrics the platform collects | `test8-guest-filesystem-rule.yml`, with user workload monitoring on |
| 9 | The diagnostic identity reads VMs and guest filesystems through the API, with no SSH, and nothing more | `test9-diag-access.yml` |
| 10 | A ReadWriteOnce data disk makes a VM not live migratable and fires `VMCannotBeEvicted` | `test10-data-disk.yml`, `virtctl addvolume` |
| 11 | A malware scan that matches ACME's own harmless signature raises `detected-malware` in Lightspeed, which reaches the EDA event stream, and does so again after a clean scan | In the guest: `dnf install yara`; the rule `ACME_Demo_Test_Implant` in `/etc/insights-client/signatures/acme-demo.yar`; the marker string in `/opt/acme-statements/.cache-helper`; `test_scan: false` and `filesystem_scan_only: [/opt/acme-statements]` in `malware-detection-config.yml`; `insights-client --collector malware-detection`. In the console, the integration's event types include Malware detection > Detected malware |

Work in a terminal whose `KUBECONFIG` points at the Virt cluster only (`~/.kube/virt-rhel`), so that nothing here touches the demo cluster. The SSH key is `~/.ssh/aiops-virt`, kept for these tests alone.

User workload monitoring is turned on by adding `enableUserWorkload: true` to the existing `cluster-monitoring-config` in `openshift-monitoring` (`oc set data`, from a saved copy of its `config.yaml`). Never apply a new config map over it: the environment's own one places monitoring on the infra nodes.

To remove everything the tests created on the cluster, delete the project: `oc delete project virt-rhel-test`. To remove the guest from our Red Hat account first, run `sudo rhc disconnect` inside it.
