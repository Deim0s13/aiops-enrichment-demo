# Red Hat's OpenShift runbooks (mirror)

A mirror of Red Hat's public runbook for `VMCannotBeEvicted`, the OpenShift Virtualization alert of scenario S8 (DD41). ACME Bank has no runbook of its own for the alert, so when its incident is enriched the enrichment service may research this page, as it researches MessageHub's documentation in the core (DD29). The alert's `runbook_url` annotation names the same runbook on GitHub.

Phase 05, run with the extension's inventory, serves these pages, with a sitemap, from a small web server in the `vendor-openshift-runbooks` namespace, reachable only through the cluster's router. The service reads them only for the VM instances listed in `demo_extension_research_sources`, only when the evidence or the incident names the alert or live migration, and only when no approved runbook covers the failure. These pages are not approved knowledge and are not loaded into the knowledge index.

`vmcannotbeevicted.html` is `alerts/openshift-virtualization-operator/VMCannotBeEvicted.md` from [openshift/runbooks](https://github.com/openshift/runbooks), at commit `879f9be6845e0b2afc901a4701710cfc365e1f0e` (9 November 2026), converted to HTML without changing its text. Each section has an `id` and the page's `last-updated` meta tag is the commit's date, as the research module expects. The runbooks are copyright Red Hat, Inc. and the repository's contributors, licensed under the Apache License, Version 2.0, a copy of which is in `LICENSE`.

To refresh the mirror, compare the page with the runbook's latest commit and update the text, the commit and the date.
