---
id: KB-RB-031
title: "acme-app-01: /var/log more than 80% full, filling with acme-statements logs (RHEL 9.x)"
type: runbook
service: acme-app-01
versions: ["9.x"]
owner: Linux Operations
access: internal
status: approved
approved_on: 2026-11-20
jobs: [rhel-varlog-reclaim]
---

# acme-app-01: /var/log more than 80% full, filling with acme-statements logs (RHEL 9.x)

## Purpose

Stop `/var/log` on the statements server filling before services on it can no longer write their logs, free space safely, and send the cause, usually a logging setting, through change.

## Scope

`acme-app-01`, the statements server, RHEL 9.x, a virtual machine on OpenShift Virtualization, with `/var/log` on its own 2 GiB filesystem as ACME's standard RHEL build requires. Other servers, and the root filesystem, are not covered.

## Service overview

`acme-app-01` runs `acme-statements`, the systemd service that renders customers' monthly statements. It writes its log to `/var/log/acme-statements/statements.log`, which `logrotate` rotates daily through `/etc/logrotate.d/acme-statements`, keeping two compressed copies. At normal logging it writes a few megabytes a day. With debug logging on, which the service turns on when the file `/etc/acme-statements/debug` exists, it writes several megabytes a second. Vendor support sometimes asks for debug logging during a case, and the change that turns it on must also turn it off.

Because `/var/log` is its own filesystem, a full `/var/log` does not stop the server: the root filesystem, SSH, the guest agent and Red Hat Lightspeed keep working. But `rsyslog`, `journald` and the services stop recording what they do, so the server loses its audit trail.

## Symptoms

- `/var/log` on acme-app-01 is more than 80% full and still filling: the `AcmeGuestVarLogFilling` alert fires.
- `/var/log/acme-statements/statements.log` is hundreds of megabytes or more, and most of its lines are `DEBUG statements.render`.
- The file `/etc/acme-statements/debug` exists.

## Diagnosis

1. Confirm what is using `/var/log`: `sudo du -x -a -d 2 /var/log`. If `/var/log/acme-statements` holds most of it, this runbook applies. If the journal (`/var/log/journal`) or another service's logs hold most of it, follow the RHEL log capacity runbook instead.
2. Check whether debug logging is on: the file `/etc/acme-statements/debug` exists, and the log's recent lines are `DEBUG`.
3. Check the configuration item's change requests for the change that turned it on, such as "Enable debug logging on acme-statements for a vendor case". If the vendor case is closed, the change should have been backed out.
4. Check that `logrotate` is working: rotated copies `statements.log.1.gz` and `statements.log.2.gz` exist and are small. If they do not, rotation is failing and the job below will not free space.

## Actions

### Level 1: free space safely

1. Run the catalogued job `rhel-varlog-reclaim` from AAP against acme-app-01. It forces a rotation of the statements log, which compresses it at once, and vacuums the systemd journal to 100 MB. It deletes no live log and changes no setting, so it is safe to run while the cause is found, and safe to repeat.
2. Check that `/var/log` is below 80%. Debug logs compress very well, so one run usually frees most of the space.
3. Do not delete or empty `statements.log` by hand. Deleting a file a service still holds open frees no space until the service restarts, and either way the evidence for the vendor case is lost.
4. Do not restart `acme-statements` to free space. It does not free space, and it interrupts statement rendering.

### Level 2: remove the cause, through change

1. If debug logging is on and its vendor case is closed, raise a standard change to back out the change that turned it on: remove `/etc/acme-statements/debug`. The service returns to normal logging within seconds, without a restart.
2. If the vendor case is still open, agree with the case owner how long debug logging must stay on, and schedule `rhel-varlog-reclaim` to run until then. Do not resize `/var/log` for a temporary setting.
3. Turning logging off is a configuration change, so it is never done by the incident's automation, whichever team runs it.

## Verification

- `/var/log` on acme-app-01 is below 80% and steady, and `AcmeGuestVarLogFilling` has cleared.
- `statements.log` grows by a few megabytes a day, not a second.
- The change that turned debug logging on is closed, backed out.

## Escalation

- Linux Operations (ACME Linux Operations) owns the server and its filesystems, runs the job and raises the change.
- The Statements application team owns `acme-statements` and its vendor case, and decides when debug logging may be turned off.
- Raise the priority if `/var/log` passes 95%: the server will soon stop recording logs, including security logs.

## Related documents

- KB-RS-048: resolution of INC0009201, debug logging left on after a vendor case filled `/var/log` on acme-app-01 (October 2026).

## Change history

| Date | Change | By |
|---|---|---|
| 2026-11-20 | Level 1 now uses the catalogued job `rhel-varlog-reclaim`; added the warning against deleting the live log, after INC0009201 | Linux Operations |
| 2026-04-08 | First version for RHEL 9 on OpenShift Virtualization | Linux Operations |
