---
id: KB-RS-045
title: "Resolution: INC0010015, payments-notify: Customer confirmations queuing due to MessageHub rate limit issues"
type: resolution
service: payments-notify
versions: ["2.x"]
owner: Payments Platform Operations
access: internal
status: approved
approved_on: 2026-12-16
source_incident: INC0010015
drafted_by: acme-knowledge-bot, from the engineer's resolution notes
---

# Resolution: INC0010015, payments-notify: Customer confirmations queuing due to MessageHub rate limit issues

## Summary

payments-notify customer confirmations are queuing: MessageHub is refusing deliveries with HTTP 429 Too Many Requests, causing a backlog of over 2,000 notifications. The incident was resolved by pausing sending and escalating to MessageHub support.

## Background

The payments-notify service was experiencing rate limit issues with MessageHub, resulting in HTTP 429 errors and a growing backlog of customer payment confirmations.

## Timeline (NZDT)

| Time | Event |
|---|---|
| 15:54 | Incident opened |
| 02:52:42 | MessageHub started rejecting deliveries with HTTP 429 |
| 02:54:27 | Backlog grew to 2100 notifications |
| 15:54 | Paused notification sending |
| 15:54 | Priority 1 case opened with MessageHub |
| 15:57 | MessageHub cleared the incident |
| 15:57 | Resumed sending and backlog drained |
| 15:57 | Incident resolved |

## What we found

- MessageHub refused deliveries with HTTP 429 for client acme-payments-notify, with Retry-After 30.
- The backlog grew to over 2,000 customer payment confirmations.
- MessageHub status page showed an incident in the region with degraded mode, halving every client's limit.
- Only one instance was sending with this client ID.

## Resolution

Paused notification sending to stop retries from counting against the reduced limit. Opened a Priority 1 case with MessageHub through the account administrator, quoting the client ID and the time the 429s began. Resumed sending once MessageHub cleared the incident, allowing the backlog to drain.

## Root cause and follow-up

- Cause: not recorded in the resolution notes.

## Lessons

- Check the MessageHub status page first.
- If MessageHub is in degraded mode, pause sending and wait; do not scale out or ask for a higher limit, which MessageHub does not grant during an incident.
