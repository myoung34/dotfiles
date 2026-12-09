---
name: optimize-ci
description: Audit GitHub Actions for waste and set a build-time baseline. Finds jobs that run when they shouldn't, preventable failures, useless or noisy jobs, over-engineered workflow code, and anything blocking Dependabot. Use when asked to optimize CI/CD, speed up builds or deploys, baseline CI timing, or cut workflow noise.
---

# Optimize CI

The goal is faster builds. The first deliverable is a **baseline**: measured
numbers every later change is judged against. No optimization is proposed
without a number behind it.

Read-only until step 6. Changes land as a PR from a worktree, after approval.

## Preconditions

- Resolve the checkout’s GitHub host and repo before calling `gh api`.
- Pipe `gh` output through `jq` or `cat`.
- Runner capacity, queueing, DLQs and EC2 cost belong to `/audit-runners`.
  Here, queue time is only a baseline column; hand its causes to that skill.

## 1. Baseline (last 14 days)

Pull every run, then per-job timings for a sample of each workflow:

```bash
repo_name="$(gh repo view --json nameWithOwner --jq .nameWithOwner)"
repo_host="$(gh repo view --json url --jq '.url | split("/")[2]')"
since="$(date -u -v-14d +%F 2>/dev/null || date -u -d '14 days ago' +%F)"
runs_file="$(mktemp)"
gh api --hostname "$repo_host" --paginate \
  "repos/$repo_name/actions/runs?created=>=$since&per_page=100" \
  --jq '.workflow_runs[] | [.id,.name,.event,.conclusion,.run_attempt,.head_branch,.created_at,.run_started_at,.updated_at] | @tsv' \
  > "$runs_file"
if [ -s "$runs_file" ]; then
  run_id="$(head -n 1 "$runs_file" | cut -f1)"
  gh api --hostname "$repo_host" --paginate \
    "repos/$repo_name/actions/runs/$run_id/jobs?per_page=100"
fi
```

Write the evidence to `$TMPDIR` and keep the path in the report. Per workflow,
and per job for the top 10 by total minutes, record:

| Metric | How |
| --- | --- |
| runs/day, by `event` | count |
| p50 / p90 wall time | `updated_at - run_started_at` |
| queue time | `run_started_at - created_at` (job `started_at - created_at` per job) |
| total runner-minutes | sum of job durations |
| failure rate | `conclusion == failure` / completed |
| rerun rate | `run_attempt > 1` |
| skipped / cancelled share | `conclusion` |

Also baseline the PR critical path: time from PR push to all required checks
green, for the 20 most recent merged PRs. That is the number developers feel.

Done when the table covers every workflow that ran in the window.

## 2. Hunt waste

Check every workflow in `.github/workflows/` against each lens. Every finding
cites a workflow, a job, and a number from step 1.

- **Runs when it shouldn't.** Missing or too-broad `paths:` filters; triggers
  on both `push` and `pull_request` for the same commit; no `concurrency:` with
  `cancel-in-progress` on PR workflows; jobs that run on docs-only or
  bot-only changes; matrix legs no change can affect; `schedule:` crons nobody
  reads.
- **Preventable failures.** Group failed jobs by failing step and error line.
  Recurring causes (flaky test, network fetch with no cache, missing LFS,
  timeouts, race on shared resource) are fixes. A first-attempt failure that
  passes on rerun is flake: count it.
- **Useless.** Jobs whose output nothing consumes, or that can never produce a
  signal. Check for jobs that skip their only useful step because an input is unset.
  unset vars/secrets, `continue-on-error: true` on a job nobody watches, steps
  that always `exit 0`.
- **Noisy.** Jobs or watchdogs that post to Slack, comment on PRs, or open
  issues where nobody acts. Check `watchdog-*`, review bots, and heartbeat
  jobs. Signal with no reader is cost.
- **Over-engineered.** Workflow logic or helper scripts far larger than the
  job's purpose: custom retry/backoff, bespoke parsers, hand-rolled caching
  where `actions/cache` or a built-in option does it. Name the one-line or
  native replacement and the lines it deletes. Check `git log` for why it grew
  before calling it waste.
- **Blocks Dependabot / bots.** Read `.github/dependabot.yml`, then list recent
  Dependabot PRs (`gh pr list --author app/dependabot --state all`). Look for
  required checks that skip on bot PRs and so never report, secrets unavailable
  to Dependabot runs, `if: github.actor != ...` guards, review-signoff or
  Linear gates bots cannot satisfy, and PRs that sit open with red checks.
- **Slow on purpose or by accident.** Jobs serialized by `needs:` that could
  run in parallel; no dependency/build cache (`uv`, yarn, turbo, Docker
  layers); full test suites where `make diff/test` scope would do; image
  rebuilds that change nothing.

Done when every workflow has been checked against every lens, and each has
either findings or an explicit "clean".

## 3. Verify before proposing

For each finding:

1. Confirm it on live data, not only YAML reading (a `paths:` filter that
   looks broad may never fire).
2. Search for an existing fix: `gh pr list --state all --search "<workflow>"`
   and `git log --oneline -- .github/workflows/<file>`.
3. Read comments in the workflow for a recorded reason. Honour it or supersede
   it with newer evidence, and say which.
4. Respect `AGENTS.md`: CI/CD changes need explicit approval.

## 4. Report

Lead with the baseline table, then findings ranked by runner-minutes or
critical-path time saved:

| # | workflow / job | lens | evidence | proposed change | saves (min/day or p90) | risk |
| - | -------------- | ---- | -------- | --------------- | ---------------------- | ---- |

Separate **faults** (broken: fix) from **choices** (working as configured:
change only if the trade shifted). A clean result for a lens is a valid
finding; do not pad.

## 5. Ask

Ask which rows to implement. Stop here until answered.

## 6. Change

One PR per approved finding (keep PRs scoped), from a fresh worktree under
`$TMPDIR`, drafted for approval before pushing. Each PR body states the
baseline number it moves and how to re-measure it after merge.
