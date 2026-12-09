---
name: audit-logs
description: Optimize and audit Datadog logs. Measures ingest and indexed volume week over week by service, sorts top sources into noise, bugs, unknown senders and keep, scans for PII and secrets, and drafts exclusion-filter changes to the IaC. Use when asked to audit logs, cut Datadog log cost, find noisy log sources, or check logs for leaked PII or secrets.
---

# Audit Logs

**Read-only against Datadog.** Query with the Datadog MCP read tools; never
call an `upsert_*`/`delete_*`/`move_*` log tool or edit in the UI. Every change
goes through a PR to the IaC path.

Verify pricing and limits from Datadog docs (`search_datadog_documentation`,
`read_datadog_documentation`); cite the page. Do not recall them from memory.

Do not trust the `creator` field on IaC-managed resources: it is the API token
owner. Attribute every change with `git log` on the IaC file.

## 1. Discover config

Read live: indexes (filters, retention, daily quota, exclusion filters),
archives (destination, query), pipelines. Then find where exclusion filters are
defined as code: grep the infra repo(s) for each filter's exact name.

If no match, or more than one location matches, **ask** which path is
authoritative before continuing. Record the path; steps 4 and 8 use it.

## 2. Measure

Run the same query for two windows, last 7 days and the prior 7 days:

- `sum:datadog.estimated_usage.logs.ingested_events{*} by {service,datadog_is_excluded}.as_count()`
- `sum:datadog.estimated_usage.logs.ingested_bytes{*} by {service,datadog_is_excluded}.as_count()`

Indexed = `datadog_is_excluded:false`; ingest = all. Report ingest and indexed
separately, each with week-over-week change, per service and in total.

Log-pattern counts in the Logs UI and pattern tools are sampled and understate
volume; size every number from these metrics or `analyze_datadog_logs`.

## 3. Classify

Rank top 10 services by ingest and top 10 by indexed. For each, sample real
logs and assign exactly one category:

- **noise**: health checks, info-level controller chatter, repeated connection
  logs. Candidate for exclusion.
- **bug**: crash loops, auth failures, repeated errors. Fix the cause and
  route it as a bug; never filter it.
- **unknown**: high ingest, 100% excluded, no obvious owner. Find the sender
  (host, source, forwarder tags, account) before anything else.
- **keep**: earns its index cost.

Done when every ranked service has a category and a sample that justifies it.

## 4. Check it isn't already handled

Before proposing an exclusion, confirm all three:

1. No existing exclusion filter already covers it (compare queries, not names).
2. No open or merged PR on the IaC path adds it: `git log -p -- <path>` and
   `gh pr list --state all --search "<service or pattern>"`.
3. No `kept: <reason>` comment in the IaC code marks it intentionally indexed.

Any hit drops the row from proposals and is noted in the report.

## 5. PII and secrets scan

Query indexed logs over the 7-day window for emails, `Bearer ` tokens,
`Authorization` headers, API-key shapes (`sk_`, `AKIA`, `ghp_`, `xox`), card
numbers and SSN shapes. Wildcard and regex matches produce false positives:
**open and read every hit**. Report confirmed hits only, with service, field,
count and one redacted example. Never paste an unredacted value anywhere.

A confirmed hit is a bug (fix the logger and add a scrubber); it is not
solved by an exclusion, which still ingests and archives the value. If it is a
live credential, say so first and stop: it is an incident (`/investigate`).

## 6. Compliance guard

Audit sources (`kubernetes.audit`, `cloudtrail`, `pgaudit`, and anything
named `*audit*`) are SOC 2 evidence. Before proposing any exclusion on one,
confirm an archive's query covers it, and flag the row as SOC 2 evidence. If no
archive covers it, the row is "keep" until one does.

## 7. Report and ask

One table, leading `#` column:

| # | service | pattern | events/day | proposed exclusion query | category |
| - | ------- | ------- | ---------- | ------------------------ | -------- |

Above it: the step 2 totals and week-over-week change, with the cost impact
from the cited Datadog pricing page. Below it: confirmed PII/secret hits,
unknown sources, and bugs.

Ask which rows to drop and which to keep indexed. Stop until answered.

## 8. Draft the PR

From a fresh worktree under `$TMPDIR`, on the IaC path from step 1:

- Add an exclusion filter for each row approved to drop.
- Add a `kept: <reason>` comment beside the index config for each row the user
  chose to keep indexed, so later runs skip it at step 4.

Show the diff and PR body, and wait for approval before committing or pushing.
