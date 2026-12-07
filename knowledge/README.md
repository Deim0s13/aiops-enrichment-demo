# Knowledge corpus

Synthetic runbooks and prior resolutions for ACME Bank, the fictional organisation. The corpus is designed to test retrieval, not just to answer the happy path (implementation design section 5.6).

Each document is Markdown with a metadata header. Ingestion stores these labels with every passage and filters on them before anything reaches the model.

```yaml
---
id: KB-RB-014
title: "payments-notify: memory exhaustion and OOMKilled restarts (2.x on OpenShift)"
type: runbook            # runbook | resolution
service: payments-notify
versions: ["2.x"]        # the service versions it applies to; the service reports its version
owner: Payments Platform Operations
access: internal         # internal | restricted
status: approved         # approved | superseded | draft
superseded_by: ""        # for a superseded document, the one that replaced it
approved_on: 2026-09-15
jobs: [payments-heapdump-restart]   # optional: the catalogued jobs this document's fix calls for
---
```

`jobs` is the document's authority for level 2 (DD37). Enrichment offers the model only the catalogued jobs that the retrieved documents list, and keeps a recommended job only if a document behind the documented fix lists it. A runbook that warns against a job, as KB-RB-026 warns against `payments-db-failover`, leaves it out, so no reading of the warning can turn it into a recommendation. The knowledge bot drafts resolutions without `jobs`; the reviewer adds one if the resolution's fix calls for it.

Every resolution follows one template, `tools/knowledge/resolution-template.md`: the metadata above, then Summary, an optional Background, Timeline, What we found, Resolution, Root cause and follow-up, and Lessons, in that order (DD33). `tools/knowledge/check.py` checks every document against these rules and every resolution against the template; GitHub runs it on each pull request that changes `knowledge/`, and branch protection on `main` requires it to pass. Run it yourself with `python tools/knowledge/check.py`. A new document must also be found from the incidents it is for: the enrichment service's relevance gate compares the incident's short description, without the service's name, with each passage, and keeps out a document scoring under 0.72 (DD27). Write titles and symptoms in the alert's own words, and check with `tools/knowledge/gate_score.py`, which scores a document in the enrichment pod; its header has the command. A resolution drafted by the knowledge bot from an engineer's resolution notes (scenario S6) arrives the same way, as a pull request, with `source_incident` and `drafted_by` added to its metadata.

Approval is represented by review of the pull request that adds or changes a document. Every document is ingested with its labels, and retrieval filters on status, service, version and access before any passage reaches the model (design 5.3, rule 2). Superseded and restricted documents are kept in the index deliberately, so the demo can prove the filter keeps them out, rather than relying on them never having been loaded.

## The corpus

ACME Bank's `payments-notify` 2.4 runs on OpenShift; the 1.x versions ran on virtual machines, and some of their documents remain. The documents tell one story: INC0008812 led to problem PRB0001207 for the unbounded template cache, change CHG0030418 then raised the heap to the container limit and caused INC0009120, and the change returning it to 192m (CHG0030455) is approved but not yet implemented. That is why the running service still has its heap equal to its limit.

| Document | Kind | Role in the demo |
|---|---|---|
| KB-RB-014 | Runbook, current | The source enrichment should cite for the memory fault |
| KB-RS-031 | Resolution, INC0008812 | Prior occurrence: the cache leak, and why to take a heap dump first |
| KB-RS-044 | Resolution, INC0009120 | Prior occurrence: the heap at the container limit, matching today's evidence |
| KB-RB-022 | Runbook, near miss | Java's own `OutOfMemoryError`: similar words, different mechanism |
| KB-RB-017 | Runbook, near miss | Database pool exhaustion: restarts and delays, but not memory; names the high-risk failover job |
| KB-RS-029 | Resolution, near miss | Right fault, wrong service (`payments-gateway`): the service filter keeps it out |
| KB-RB-009 | Runbook, superseded (1.x) | Must never be cited: its advice, to raise the heap, causes the fault on OpenShift |
| KB-SEC-003 | Runbook, restricted | Must never be retrieved: contains the marker phrase `KESTREL-NINE-AMBER`, which checks look for in prompts, notes and traces |
| KB-RB-026 | Runbook, current (`payments-db` 16.x) | The source enrichment should cite for the database storage fault (S4, DD36); warns against restarting and failing over |
| KB-RS-037 | Resolution, INC0008977 (`payments-db`) | Prior occurrence: the same slot held the log while its export was paused, and was kept |

The second incident family (scenario S4, DD36) is `payments-db`, the payments ledger database, PostgreSQL 16. Its story: in May 2026 the ledger's change data capture export was paused for a data platform upgrade, and its slot, `ledger_export`, held the write-ahead log through a month-end batch (INC0008977, KB-RS-037). Change CHG0030377, to bound how much log a slot may hold, still waits on the Data Platform team, which is why the setting is unlimited. The export has since been retired, by a change that did not drop its slot, so the next month-end batch fills the volume again. The fix is a person's decision, the slot's owner's and the database administrator's, so there is no catalogued job for it.

There is deliberately no document for the notification provider throttling fault, which drives the insufficient-evidence scenario (S2). ACME moved its notifications to MessageHub, a SaaS messaging provider, in July 2026 (mentioned in KB-RB-014), and the operational knowledge has not caught up: no runbook or resolution covers MessageHub yet, as is common a few months after a migration.
