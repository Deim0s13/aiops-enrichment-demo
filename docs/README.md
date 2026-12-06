# Documentation

| Document | Purpose |
|---|---|
| [implementation-design.md](implementation-design.md) | How the demo implements the reference architecture, demo design decisions, interfaces, identities, deployment, acceptance criteria and open items |
| [implementation-plan.md](implementation-plan.md) | Milestones, tasks, exit criteria, timeline and risks for building the demo |
| [laptop-setup.md](laptop-setup.md) | Operator laptop setup: tools, Vault, loading secrets (including the optional knowledge bot), building the execution environment and running preflight |
| [model-selection.md](model-selection.md) | The test that chose the enrichment service's model (Qwen3 8B): cases, scoring, decision rule, and what a single-GPU demo can and cannot show. Its reports are in [model-selection/](model-selection/) |
| [build-guide.md](build-guide.md) | Building the demo on a new demo environment: starting a session, loading the cluster secrets, preflight, each build phase, running the scenarios by hand, and `verify.yml` and `reset.yml` |

The reference architecture this demo implements (architecture on a page and technical architecture, reference set 1.2) will be added here in a generic form, without customer names.
