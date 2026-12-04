---
id: KB-RS-037
title: "Resolution: INC0008977, payments-db data volume more than 75% full while a paused export's slot held the write-ahead log"
type: resolution
service: payments-db
versions: ["16.x"]
owner: Database Operations
access: internal
status: approved
approved_on: 2026-06-04
---

# Resolution: INC0008977, payments-db data volume more than 75% full while a paused export's slot held the write-ahead log

## Summary

On 30 May 2026, during the month-end batch, the `payments-db` data volume rose from 40% to 88% in under an hour. The ledger kept writing and no payments failed, but it came within about 25 minutes of running out of space. Priority 2.

## Background

The Data Platform team had paused the ledger's change data capture export the evening before, for an upgrade of the data platform. The export reads the ledger through a logical replication slot, which kept holding the write-ahead log while the export was paused.

## Timeline (NZDT)

| Time | Event |
|---|---|
| 21:05 | Month-end batch starts |
| 21:40 | `PaymentsDbVolumeFilling` fires at 76% |
| 21:52 | On-call database administrator finds slot `ledger_export` inactive, holding 1.1 GB of write-ahead log |
| 22:10 | Data Platform team confirms the export is paused, not retired, and restarts it early |
| 22:35 | The export catches up; the log in `pg_wal` falls back and the volume returns to 44% |

## What we found

- The write-ahead log, not table data, was filling the volume: `pg_wal` grew with every batch commit and did not shrink at checkpoints.
- Slot `ledger_export` was inactive, with no consumer connected, and held all the log written since the export was paused.
- `max_slot_wal_keep_size` was unset, so nothing would have stopped the slot holding log until the disk was full.
- No other slot existed, and archiving was healthy.

## Resolution

The database administrator confirmed with the Data Platform team that the export was paused, not retired, so the slot was kept. The team restarted the export early. Once it had read the held log, PostgreSQL removed the log at the next checkpoints and the volume fell back to 44%. No space was added and PostgreSQL was not restarted.

## Root cause and follow-up

- Cause: an export paused for an upgrade, with its slot left holding log, during the month-end batch.
- Change CHG0030377, to set `max_slot_wal_keep_size` to 20% of the volume, was raised and is waiting on the Data Platform team's agreement to how far an export may fall behind.
- KB-RB-026 was updated: check change requests for a paused or retired consumer, and do not fail over.

## Lessons

- An inactive slot holding most of the log is the signature: check `pg_replication_slots` before anything else.
- Whether to drop a slot is the owner's decision. A paused consumer needs its slot; a retired one's slot should have been dropped when it was retired.
