---
id: KB-RS-045
title: "Resolution: INC0010070, payments-notify: Customer confirmations are queuing: MessageHub is refusing deliveries"
type: resolution
service: payments-notify
versions: ["2.x"]
owner: Payments Platform Operations
access: internal
status: approved
approved_on: 2026-12-07
source_incident: INC0010070
drafted_by: acme-knowledge-bot, from the engineer's resolution notes
---

# Resolution: INC0010070, payments-notify: Customer confirmations are queuing: MessageHub is refusing deliveries

## Summary

payments-notify customer confirmations are queuing: MessageHub is refusing deliveries with HTTP 429. The backlog grew to over 2,000 notifications. Priority 2. Incident resolved in 3 minutes.

## Background

The payments-notify service encountered MessageHub throttling due to exceeding its request limit, leading to a backlog of customer payment confirmations.

## Timeline (NZDT)

| Time | Event |
|---|---|
| 18:03 | Incident opened |
| 05:02:05 | MessageHub began refusing deliveries with HTTP 429 |
| 05:04:05 | Backlog reached 2,400 notifications |
| 05:02:05 | MessageHub status page showed degraded mode |
| 05:02:05 | Paused notification sending |
| 05:02:05 | Priority 1 case opened with MessageHub |
| 18:18 | MessageHub cleared the incident |
| 18:18 | Resumed sending and backlog drained |
| 18:06 | Incident resolved |

## What we found

- MessageHub refused deliveries with HTTP 429 for client acme-payments-notify, with Retry-After 30.
- The backlog grew to over 2,000 customer payment confirmations.
- MessageHub status page showed an incident in the region with degraded mode, which halves every client's limit.
- Only one instance sends with this client ID.

## Resolution

Paused notification sending to stop retries from counting against the reduced limit. Opened a Priority 1 case with MessageHub through the account administrator, quoting the client ID and the time the 429s began. Resumed sending after MessageHub cleared the incident, allowing the backlog to drain.

## Root cause and follow-up

- Cause: not recorded in the resolution notes.

## Lessons

- Check the MessageHub status page first. If MessageHub is in degraded mode, pause sending and wait; do not scale out or ask for a higher limit, which MessageHub does not grant during an incident.
