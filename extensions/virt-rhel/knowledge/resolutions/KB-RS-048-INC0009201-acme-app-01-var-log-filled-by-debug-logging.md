---
id: KB-RS-048
title: "Resolution: INC0009201, acme-app-01 /var/log more than 80% full after debug logging was left on"
type: resolution
service: acme-app-01
versions: ["9.x"]
owner: Linux Operations
access: internal
status: approved
approved_on: 2026-10-23
source_incident: INC0009201
jobs: [rhel-varlog-reclaim]
---

# Resolution: INC0009201, acme-app-01 /var/log more than 80% full after debug logging was left on

## Summary

On 21 October 2026, `/var/log` on the statements server acme-app-01 rose from 15% to 91% in about 40 minutes, two days after a vendor case that had needed debug logging was closed. No statements were lost, but the server stopped short of losing its system and security logs. Priority 2.

## Background

On 14 October, change CHG0030512, "Enable debug logging on acme-statements for a vendor case", turned on debug logging for the statements renderer's vendor. The vendor closed the case on 19 October, but the change's back-out step was not done.

## Timeline (NZDT)

| Time | Event |
|---|---|
| 13:10 | Month-end statement rendering starts; debug output rises with it |
| 13:44 | `AcmeGuestVarLogFilling` fires at 81% |
| 13:52 | On-call Linux engineer finds `statements.log` at 1.4 GB, almost all `DEBUG statements.render` lines |
| 13:58 | Engineer runs `rhel-varlog-reclaim`; `/var/log` falls to 22% |
| 14:15 | Engineer finds CHG0030512 still open, with debug logging on, and its vendor case closed |
| 14:40 | Standard change CHG0030561 removes `/etc/acme-statements/debug`; the log returns to normal |

## What we found

- `/var/log/acme-statements/statements.log` held almost all of `/var/log`, and its lines were `DEBUG statements.render`, written several megabytes a second.
- The file `/etc/acme-statements/debug` existed, left by CHG0030512, whose vendor case had been closed two days before.
- Rotation was healthy: the compressed copies were small, so a forced rotation would free the space.
- The journal and other logs were a few megabytes, and the root filesystem was unaffected.

## Resolution

The engineer ran the catalogued job `rhel-varlog-reclaim` against acme-app-01, which forced a rotation of the statements log and vacuumed the journal. The rotated log compressed to a few megabytes and `/var/log` fell to 22%. A standard change then backed out CHG0030512 by removing `/etc/acme-statements/debug`, and the service returned to normal logging without a restart.

## Root cause and follow-up

- Cause: debug logging turned on for a vendor case and not turned off when the case closed.
- Problem PRB0040217: make the back-out of a debug logging change a task that closes with the vendor case. Owner: Statements application team.
- KB-RB-031 was updated to name `rhel-varlog-reclaim` and to warn against deleting the live log.

## Lessons

- A log of `DEBUG` lines filling `/var/log` points to a logging change: check the configuration item's change requests before anything else.
- Reclaiming the space and removing the cause are two steps: the job buys time, and the change ends it.
