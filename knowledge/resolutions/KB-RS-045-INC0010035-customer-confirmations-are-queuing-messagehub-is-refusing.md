---
id: KB-RS-045
title: "Resolution: INC0010035, payments-notify: Customer confirmations are queuing: MessageHub is refusing deliveries"
type: resolution
service: payments-notify
versions: ["2.x"]
owner: Payments Platform Operations
access: internal
status: approved
approved_on: 2026-12-03
source_incident: INC0010035
drafted_by: acme-knowledge-bot, from the engineer's resolution notes
---

# Resolution: INC0010035, payments-notify: Customer confirmations are queuing: MessageHub is refusing deliveries

## Summary

payments-notify customer confirmations are queuing: MessageHub is refusing deliveries with HTTP 429 Too Many Requests errors. The backlog grew to over 2,000 notifications, and the issue was resolved by pausing sending and escalating to MessageHub.

## Background

The payments-notify service was experiencing HTTP 429 Too Many Requests errors from MessageHub, leading to a backlog of customer payment confirmations.

## Timeline (NZDT)

| Time | Event |
|---|---|
| 15:04 | Incident opened |
| 02:02:21 | MessageHub started rejecting deliveries with HTTP 429 |
| 02:04:16 | Backlog reached 2300 notifications |
| 15:19 | MessageHub incident cleared |
| 15:06 | Incident resolved |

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
