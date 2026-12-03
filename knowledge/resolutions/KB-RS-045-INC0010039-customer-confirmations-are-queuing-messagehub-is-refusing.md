---
id: KB-RS-045
title: "Resolution: INC0010039, payments-notify: Customer confirmations are queuing: MessageHub is refusing deliveries"
type: resolution
service: payments-notify
versions: ["2.x"]
owner: Payments Platform Operations
access: internal
status: approved
approved_on: 2026-12-03
source_incident: INC0010039
drafted_by: acme-knowledge-bot, from the engineer's resolution notes
---

# Resolution: INC0010039, payments-notify: Customer confirmations are queuing: MessageHub is refusing deliveries

## Summary

payments-notify customer confirmations are queuing: MessageHub is refusing deliveries with HTTP 429 Too Many Requests, leading to a backlog of over 2,000 notifications. The incident was resolved by pausing sending and escalating to MessageHub support.

## Background

The payments-notify service encountered HTTP 429 Too Many Requests errors from MessageHub, leading to a backlog of customer payment confirmations.

## Timeline (NZDT)

| Time | Event |
|---|---|
| 15:58 | Incident opened |
| 16:00 | MessageHub status page shows degraded mode |
| 16:00 | Paused notification sending |
| 16:00 | Priority 1 case opened with MessageHub |
| 16:15 | MessageHub clears the incident |
| 16:20 | Resumed sending and backlog drained |
| 16:01 | Incident resolved |

## What we found

- MessageHub refused deliveries with HTTP 429 Too Many Requests for client acme-payments-notify, with Retry-After 30.
- The backlog grew to over 2,000 customer payment confirmations.
- MessageHub status page showed an incident in the region with degraded mode, halving every client's limit.
- Only one instance was sending with this client ID.

## Resolution

Paused notification sending to stop retries from counting against the reduced limit. Opened a Priority 1 case with MessageHub through the account administrator, quoting the client ID and the time the 429s began. Resumed sending after MessageHub cleared the incident, allowing the backlog to drain.

## Root cause and follow-up

- Cause: not recorded in the resolution notes.

## Lessons

- Check the MessageHub status page first.
- If MessageHub is in degraded mode, pause sending and wait; do not scale out or ask for a higher limit during an incident.
