---
id: KB-RB-026
title: "payments-db: data volume more than 75% full, filling with write-ahead log held by a replication slot (PostgreSQL 16.x)"
type: runbook
service: payments-db
versions: ["16.x"]
owner: Database Operations
access: internal
status: approved
approved_on: 2026-12-04
---

# payments-db: data volume more than 75% full, filling with write-ahead log held by a replication slot (PostgreSQL 16.x)

## Purpose

Stop the payments ledger database's volume filling before PostgreSQL runs out of space, find the replication slot that is holding the write-ahead log, and remove the cause with the slot owner's agreement.

## Scope

`payments-db`, the payments ledger database, PostgreSQL 16.x on OpenShift in the `demo-payments` namespace, with its data and write-ahead log on one volume. Other databases and earlier PostgreSQL versions are not covered.

## Service overview

`payments-db` holds the payments ledger. Every payment service that books, settles or confirms a payment writes to it, so when it stops accepting writes, payments fail. It runs with `wal_level = logical` because the ledger has fed other systems through logical replication slots: a slot keeps every write-ahead log segment its consumer has not yet confirmed. `max_slot_wal_keep_size` is not set, so a slot whose consumer has stopped can hold log until the volume is full. Month-end and settlement batches write heavily, so a held slot fills the volume fastest at the worst time.

## Symptoms

- The data volume is more than 75% full and still filling: the `PaymentsDbVolumeFilling` alert fires.
- Most of the volume is write-ahead log in `pg_wal`, not table data, and it keeps growing after checkpoints.
- A replication slot is inactive, with no consumer connected, and holds hundreds of megabytes or more of log.
- If the volume fills, PostgreSQL stops with `PANIC: could not write to file "pg_wal/xlogtemp...": No space left on device`, and every write to the ledger fails.

## Diagnosis

1. Confirm what is using the volume. If the write-ahead log is a large share of it and growing, a slot or failing archiving is holding it. If table data is most of it, this runbook does not apply: follow capacity management instead.
2. List the replication slots, whether each is active, and how much log each holds: `SELECT slot_name, slot_type, active, pg_size_pretty(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)) FROM pg_replication_slots;`. An inactive slot holding most of the log is the cause.
3. Find the slot's owner and its consumer. Logical slots on `payments-db` belong to the Data Platform team's exports. Check the configuration item's change requests: a recent change that decommissioned or paused an export, without dropping its slot, is the usual cause.
4. Check `max_slot_wal_keep_size`. Unset (`-1`) means nothing stops a slot holding log until the disk is full.

## Actions

### Level 1: keep the database writing

1. Watch how fast the volume is filling. Above 90%, or filling faster than the owner can be reached, expand the volume through an emergency change to buy time. Expanding buys time only: the slot keeps holding log.
2. Contact the slot's owner, the Data Platform team, with the slot's name, how much log it holds and since when.
3. Do not restart PostgreSQL. A restart frees no space, and a restart on a nearly full volume can fail during recovery.
4. Do not fail over with `payments-db-failover`. It is for a confirmed primary failure, it interrupts every payments service for up to two minutes, and it decides the slot's fate without its owner: on PostgreSQL 16, logical slots are not carried to the standby.
5. Never delete files from `pg_wal` by hand. It corrupts the database.

### Level 2: remove the cause, with the owner's agreement

1. If the owner confirms the consumer is decommissioned, as a closed change request recording its removal shows, the database administrator drops the slot: `SELECT pg_drop_replication_slot('slot_name');`. Dropping a slot cannot be undone: a consumer that still needs it would have to start again from a fresh snapshot.
2. Run `CHECKPOINT;`, then check that the log in `pg_wal` has shrunk and the volume is below 75%. PostgreSQL removes the log no slot needs at the next checkpoint.
3. If the consumer is only paused, restart the consumer instead, and let it catch up. Do not drop the slot.
4. Raise a standard change to set `max_slot_wal_keep_size` to about 20% of the volume, so a slot that falls behind that far is invalidated before the disk fills.

## Verification

- The volume is below 75% full and `PaymentsDbVolumeFilling` has cleared.
- `pg_replication_slots` lists only slots with an active consumer, each holding little log.
- The log in `pg_wal` stays steady across checkpoints.

## Escalation

- Database Operations (ACME Database Operations) owns the database and applies the fix.
- The Data Platform team owns the logical slots and their consumers, and must agree before a slot is dropped.
- Raise a major incident if the volume passes 95%, or if PostgreSQL stops accepting writes.

## Related documents

- KB-RS-037: resolution of INC0008977, a paused export's slot during a data platform upgrade (May 2026).
- KB-RB-017: `payments-notify` database connection pool exhaustion, which names the failover job and when it applies.

## Change history

| Date | Change | By |
|---|---|---|
| 2026-12-04 | Title and first symptom in the alert's own words, so the runbook is found from the incident | Database Operations |
| 2026-10-02 | Added the decommissioned-consumer check and the warning against failing over, after INC0008977 | Database Operations |
| 2026-03-11 | First version for PostgreSQL 16 on OpenShift | Database Operations |
