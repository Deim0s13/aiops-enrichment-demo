# AI-assisted incident enrichment: demo kit

A reproducible demonstration of AI-assisted incident enrichment using Red Hat Ansible Automation Platform (AAP) and Red Hat OpenShift AI, with a ServiceNow developer instance as the ITSM tool. A fictional bank, ACME Bank, runs a payments notification service that fails in realistic ways. When it does, an incident is raised in ServiceNow, and before an engineer has opened it, the incident carries an AI-labelled work note: what the evidence shows, the approved runbook or past resolution that applies, each claim cited, and the catalogued AAP job that fixes it. The engineer launches that job under their own account. When they resolve the incident, what fixed it can become approved knowledge through a pull request that a person reviews.

The whole environment is built and configured with Ansible playbooks, so it can be rebuilt from an empty cluster whenever a demo environment expires.

> **Status:** milestones M1 to M4 are complete: the build, the trigger, read-only diagnostics, retrieval from an approved knowledge index, the model call through a gateway, citation checks, tracing, and the first half of the knowledge loop, all proved on a cluster. The knowledge loop's index refresh after a merge (M4.12) is written and not yet run on a cluster. M5 is under way: level 2, the catalogued job the work note links to and the on-call engineer launches (DD35), is proved on a cluster. A second incident family, the payments ledger database filling with log held by an abandoned replication slot (M5.3 to M5.6, DD36), is proved on a cluster. Demo readiness (M6) follows. [The implementation plan](docs/implementation-plan.md) has the detail.

## How it works

Everything except ServiceNow and GitHub runs on one single-node OpenShift cluster with one NVIDIA L4 GPU. White boxes are what this repository builds and deploys; grey ones are platform or SaaS services it configures; the red-edged groups are the Red Hat platforms. The numbers match the steps below.

```mermaid
flowchart LR
  subgraph PAY["demo-payments"]
    direction TB
    APP["payments-notify<br/>Java service"]
    DB[("payments-db<br/>PostgreSQL 16")]
    MON["User workload monitoring<br/>Prometheus, Alertmanager"]
  end

  subgraph AAPNS["Ansible Automation Platform 2.7"]
    direction TB
    EDA["Event-Driven Ansible<br/>integration stand-in, trigger"]
    WF["Enrichment workflow<br/>five read-only diagnostics,<br/>then the work note"]
    JOB["Catalogued job<br/>heap dump and restart"]
  end

  subgraph SN["ServiceNow"]
    INC["Incident, assigned to<br/>its CI's team"]
  end

  ENG(["On-call engineer"])

  subgraph ENR["aiops-enrichment"]
    direction TB
    SVC["Enrichment service<br/>retrieval, schema,<br/>citation check"]
    KB[("Knowledge index<br/>pgvector")]
  end

  subgraph RHOAI["OpenShift AI 3.5"]
    direction TB
    GW["Models-as-a-Service<br/>gateway"]
    LLM["vLLM, Qwen3 8B FP8<br/>on the L4 GPU"]
    ML["MLflow traces"]
  end

  VD["vendor-messagehub<br/>fictional vendor docs"]

  subgraph GH["GitHub"]
    direction TB
    BOT["acme-knowledge-bot"]
    REPO["This repository"]
  end

  APP -- metrics --> MON
  DB -- metrics --> MON
  MON -- "1 alert" --> EDA
  EDA -- "2 raise" --> INC
  INC -- "3 event" --> EDA
  EDA -- launch --> WF
  WF -- "4 scoped reads" --> PAY
  WF -- "5 evidence" --> SVC
  SVC --> KB
  SVC -. "no documented fix" .-> VD
  SVC -- "API key" --> GW
  GW --> LLM
  SVC -. trace .-> ML
  WF -- "6 work note" --> INC
  INC -- notify --> ENG
  ENG -- "7 launch" --> JOB
  JOB -- restart --> APP
  INC -- "8 resolved,<br/>Knowledge ticked" --> BOT
  BOT -- "pull request,<br/>merged by a person" --> REPO
  REPO -- "index refresh" --> KB

  classDef ours fill:#ffffff,stroke:#555555,color:#151515
  classDef ext fill:#f2f2f2,stroke:#8a8a8a,color:#151515
  class APP,DB,EDA,WF,JOB,SVC,KB,REPO,VD ours
  class INC,BOT,MON,GW,LLM,ML ext
  style AAPNS fill:#fdecec,stroke:#ee0000
  style RHOAI fill:#fdecec,stroke:#ee0000
  style PAY fill:#f5f5f5,stroke:#8a8a8a
  style ENR fill:#f5f5f5,stroke:#8a8a8a
  style SN fill:#eef4fb,stroke:#5b7fa6
  style GH fill:#eef4fb,stroke:#5b7fa6
```

1. A fault in `payments-notify`, a small Java service, or in `payments-db`, its ledger database, fires an alert in OpenShift's user workload monitoring.
2. Alertmanager posts the alert to Event-Driven Ansible. A stand-in for the bank's monitoring integration, with its own identities, raises one ServiceNow incident per service and problem.
3. A ServiceNow business rule posts qualifying incidents to a second EDA event stream, which launches the enrichment workflow in AAP.
4. Read-only diagnostics gather evidence in parallel: pod status, metrics, recent changes and logs, and for a database, its replication slots and write-ahead log. They run as identities that can only read.
5. The enrichment service retrieves approved passages for the service and its running version from a pgvector knowledge index, asks a self-hosted model (Qwen3 8B on OpenShift AI, through its Models-as-a-Service gateway) for an answer in a fixed schema, checks every claim against what it cites, and records the call as a trace in MLflow.
6. The workflow writes the work note back to the incident as an identity that can only add notes and set the enrichment fields. If anything fails, the incident gets an "enrichment unavailable" note and carries on as normal.
7. Where the catalogue has a job for the problem, the note links to it in AAP. Only the on-call engineer's account can launch it, and the job checks the incident and the pod before it acts (level 2).
8. An engineer who resolves the incident with Knowledge ticked gets a drafted resolution as a pull request from a GitHub App. Once a person approves and merges it, the knowledge index refreshes, and the next incident of that kind uses it.

The model proposes; deterministic controls authorise. Every identity in the flow can do only its own step, and each build phase proves that by trying to break its controls and reading the outcome back from ServiceNow or the cluster.

## What the demo shows

| Scenario | What the audience sees |
|---|---|
| S1 Value | A memory fault that keeps recurring raises an incident, and a cited work note with the documented fix and a link to the catalogued job appears within minutes. The engineer launches the job, which takes a heap dump and replaces the pod, and the service stays up |
| S2 Trust | A fault with no runbook, provider throttling, produces "no documented fix" and no job. Fixes researched in the provider's public documentation are given with their citations, labelled as not approved by ACME |
| S3 Failure handling | With the model gateway key revoked, incident handling carries on untouched, and "enrichment unavailable" is recorded on the incident |
| S4 Scaling | A second incident family, added with new Ansible content and knowledge only: the payments ledger database's volume fills while an abandoned replication slot holds its log. The incident goes to the database team, and the note gives the runbook's fix, which stays a person's decision, and no job |
| S5 Traceability | Any work note can be followed to its model trace, prompt version, sources and AAP job |
| S6 The knowledge loop | The engineer's resolution notes become a pull request that a person approves; the next S2 incident uses the approved fix |

`verify.yml` checks the acceptance criteria behind these, including prompt injection, sensitive data in logs, restricted and superseded documents, idempotency and concurrent updates.

All data is fictional: a fictional organisation, ACME Bank, with fictional services, a synthetic knowledge corpus and a fictional vendor's documentation.

## Optional extension: RHEL on OpenShift Virtualization

[`extensions/virt-rhel/`](extensions/virt-rhel/README.md) adds three scenarios on a second demo environment with OpenShift Virtualization, reached from the demo cluster over the internet:

| Scenario | What the audience sees |
|---|---|
| S7 RHEL | `/var/log` fills on a RHEL guest after debug logging was left on. The incident goes to the Linux team, and the note gives the runbook's fix with a link to a catalogued job that reclaims the space, while the logging change goes through change management |
| S8 Platform | A VM becomes impossible to live migrate, which would stall a node drain or upgrade. The incident goes to the virtualisation team, and with no ACME runbook the note cites Red Hat's public runbook for the alert |
| S9 Security | Red Hat Lightspeed's malware detection matches ACME's own signature on a guest. The incident goes to security operations, with Lightspeed's evidence, and containment stays a person's decision |

The core builds and runs without it. Once it is enabled, every core phase runs with the extension's inventory as well as the core's (`-i inventory/hosts.yml -i extensions/virt-rhel/inventory/hosts.yml`), so that a rebuild keeps what it adds. Its design is in [extensions/virt-rhel/design.md](extensions/virt-rhel/design.md), and its build steps, and how far it has got, in [its README](extensions/virt-rhel/README.md).

## Documentation

- [Implementation design](docs/implementation-design.md): how the demo implements the reference architecture, its design decisions (DD01 onwards), identities, what it simplifies, and the acceptance criteria
- [Implementation plan](docs/implementation-plan.md): milestones, tasks, exit criteria and the backlog
- [Laptop setup](docs/laptop-setup.md): tools, Vault, secrets, the knowledge bot's GitHub App and preflight
- [Build guide](docs/build-guide.md): building the demo on each new demo environment, running the scenarios, verify and reset
- [Model selection](docs/model-selection.md): how the model was chosen, and what a single-GPU demo can and cannot show
- [RHEL on OpenShift Virtualization](extensions/virt-rhel/README.md): the optional extension's build steps, with its [design](extensions/virt-rhel/design.md) and [connectivity tests](extensions/virt-rhel/tests/README.md)
- [Security and secrets](SECURITY.md): how secrets are handled and the rules for contributors
- [Contributing](CONTRIBUTING.md), and [AGENTS.md](AGENTS.md) for AI coding assistants

## Repository layout

```text
aiops-enrichment-demo/
├── site.yml, reset.yml, verify.yml   build, reset between demos, check the acceptance criteria
├── ansible.cfg, ansible-navigator.yml
├── secrets.example.yml               template for the secrets you bring; never filled in here
├── inventory/                        environment settings (no secrets)
├── playbooks/                        build phases, run from your laptop
├── roles/                            roles used by the build phases
├── evaluation/                       the model selection test, run from your laptop
├── automation/                       playbooks AAP runs as job templates
│   ├── integration/                  stand-in for the monitoring-to-ITSM integration
│   ├── diagnostics/                  read-only evidence gathering
│   ├── enrichment/                   workflow steps: call the enrichment service, write the work note
│   ├── remediation/                  catalogued jobs the on-call engineer launches (level 2)
│   ├── knowledge/                    the knowledge loop: draft a resolution, refresh the index
│   └── demo/                         presenter tools, such as triggering a fault
├── rulebooks/                        Event-Driven Ansible rulebooks
├── collections/
│   ├── requirements.yml              collections used by the build and by AAP
│   └── ansible_collections/demo/aiops/   reusable roles for diagnostics, ITSM write-back and remediation
├── execution-environment/            execution environment definition
├── services/
│   ├── enrichment/                   enrichment service source (Python), built in-cluster
│   └── payments-notify/              sample service with reproducible faults (Java), built in-cluster
├── knowledge/                        synthetic runbooks and resolutions, with approval metadata
├── vendor-docs/                      a fictional vendor's public documentation, which enrichment may research
├── tools/knowledge/                  the resolution template and the check every knowledge change must pass
├── extensions/virt-rhel/             optional: RHEL guests on OpenShift Virtualization, and Red Hat Lightspeed, on a second environment
├── .github/workflows/                lint, and the knowledge template check on pull requests
└── docs/
```

There are two kinds of playbook in this repository, separated by who runs them. `playbooks/` builds the environment and runs from your laptop through `ansible-navigator`. `automation/` and `rulebooks/` are the content AAP runs inside the demo, and this repository is the AAP project they are synced from.

## Prerequisites

**On your laptop**

- Podman
- `ansible-navigator`, `ansible-builder` and `pre-commit`
- HashiCorp Vault Community Edition, run as a container by `playbooks/00_secrets.yml`

**Accounts and entitlements, each your own**

- A Red Hat account with an OpenShift pull secret, an AAP subscription manifest, and Automation Hub access for certified collections
- A ServiceNow Personal Developer Instance (PDI)
- A GitHub account, with a fine-grained token that can read this repository (or your fork) for AAP's project. For the knowledge loop (S6), a GitHub App of your own and a second token that can write to the repository, for resetting what the demo learned; laptop setup walks through both

**Demo environment**

- Single-node OpenShift with OpenShift AI 3.5 on an AWS g6.16xlarge (64 vCPU, 256 GiB, one NVIDIA L4), with a root volume of about 500 GB. The build was developed on Red Hat Demo Platform environments

## Getting started

Start with [docs/laptop-setup.md](docs/laptop-setup.md), which takes you from a bare laptop to a passing preflight check before any demo environment exists. Then follow [docs/build-guide.md](docs/build-guide.md) for each new environment. In outline:

```bash
# One-off setup on the laptop
ansible-galaxy collection install -r collections/requirements-laptop.yml
ansible-playbook playbooks/00_secrets.yml          # starts and configures Vault on your laptop
# Load your secrets into Vault (see laptop setup), then in each terminal:
source ~/.config/aiops-demo/approle.env
ansible-navigator run playbooks/00_preflight.yml -e preflight_include_cluster=false

# For each new demo environment (build guide): load the cluster's secrets, then run each phase in turn
ansible-navigator run playbooks/01_platform.yml    # and so on, to 06_enrichment.yml
ansible-playbook playbooks/07_execution_environment.yml   # publishes the execution environment
ansible-navigator run playbooks/07_aap_content.yml
ansible-navigator run playbooks/08_workload.yml
ansible-navigator run verify.yml                   # check the acceptance criteria

# Between demos
ansible-navigator run reset.yml
```

`site.yml` runs phases 00 to 08 in one go, once the execution environment is published, but the build guide's phase by phase route is easier to follow and recover from. `00_secrets.yml` and `07_execution_environment.yml` run with `ansible-playbook` directly rather than inside the execution environment, because they work with Vault and Podman on your laptop. Everything else runs inside it.

## Licence

Apache License 2.0. See [LICENSE](LICENSE).

This is an independent demonstration kit. It is not a Red Hat product and is not supported by Red Hat.
