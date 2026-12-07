# Virt cluster connectivity tests

These files support the first tests for the optional RHEL on OpenShift Virtualization extension. They need only the Virt cluster, not the AI incident enrichment demo, and nothing in the core build uses them.

| Test | What it proves | Uses |
|---|---|---|
| 1 | OpenShift Virtualization is healthy and has a RHEL 9 boot source | `oc` |
| 2 | Our RHEL 9 VM boots and its console opens | `rhel9-test-vm.yml`, `virtctl` |
| 3 | SSH and Ansible reach the guest through the cluster's API, with no new exposure | `inventory.yml` |
| 4 | The guest reaches console.redhat.com and registers to our account with `rhc` | the guest's shell |
| 5 | Pods on the Virt cluster reach the internet over HTTPS, as its Alertmanager will need | `oc run` |
| 6 | Our Hybrid Cloud Console account can create an Event-Driven Ansible integration | the console |

Work in a terminal whose `KUBECONFIG` points at the Virt cluster only (`~/.kube/virt-rhel`), so that nothing here touches the demo cluster. The SSH key is `~/.ssh/aiops-virt`, kept for these tests alone.

To remove everything the tests created on the cluster, delete the project: `oc delete project virt-rhel-test`. To remove the guest from our Red Hat account first, run `sudo rhc disconnect` inside it.
