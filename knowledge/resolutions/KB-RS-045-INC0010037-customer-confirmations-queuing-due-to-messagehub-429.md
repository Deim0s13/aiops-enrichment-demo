---
id: KB-RS-045
title: "Resolution: INC0010037, payments-notify: Customer confirmations queuing due to MessageHub 429 errors"
type: resolution
service: payments-notify
versions: ["2.x"]
owner: Payments Platform Operations
access: internal
status: approved
approved_on: 2026-12-03
source_incident: INC0010037
drafted_by: acme-knowledge-bot, from the engineer's resolution notes
---

# Resolution: INC0010037, payments-notify: Customer confirmations queuing due to MessageHub 429 errors

## Summary

payments-notify customer confirmations are queuing: MessageHub is refusing deliveries with HTTP 429 Too Many Requests. The backlog grew to over 2,000 notifications. Priority: 2. Incident opened at 2026-12-03 15:30 NZDT, resolved at 2026-12-03 15:33 NZDT.

## Background

The payments-notify service was experiencing HTTP 429 Too Many Requests errors from MessageHub, which was in degraded mode, reducing the request limit for all clients.

## Timeline (NZDT)

| Time | Event |
|---|---|
| 15:30 | Incident opened |
| 02:28:52 UTC | MessageHub started rejecting deliveries with HTTP 429 |
| 02:30:42 UTC | Backlog reached 2200 notifications |
| 02:28:46 UTC | MessageHub status page showed degraded mode |
| 15:30 | Paused notification sending |
| 15:30 | Priority 1 case opened with MessageHub |
| 15:45 | MessageHub cleared the incident |
| 15:33 | Resumed sending and backlog drained |
| 15:33 | Incident resolved |

## What we found

- MessageHub refused deliveries with HTTP 429 for client acme-payments-notify, with Retry-After 30.
- The backlog grew to over 2,000 customer payment confirmations.
- MessageHub status page showed an incident in the region with degraded mode, which halves every client's limit.
- Only one instance sends with this client ID.

## Resolution

Paused notification sending to stop retries from counting against the reduced limit. Opened a Priority 1 case with MessageHub through the account administrator, quoting the client ID and the time the 429s began. Resumed sending once MessageHub cleared the incident, allowing the backlog to drain.

## Root cause and follow-up

- Cause: not recorded in the resolution notes.

## Lessons

- Check the MessageHub status page first.
- If MessageHub is in degraded mode, pause sending and wait; do not scale out or ask for a higher limit, which MessageHub does not grant during an incident.
