---
name: what-do
description: Reconcile Linear with reality and list everything the user owes — PR reviews and replies, Slack promises and asks, meeting action items, stale or shipped Linear tickets — then propose the Linear changes that make it true. Use when asked "what do I do", "what's on my plate", "make sure Linear is up to date with reality", "what did I forget", "what am I behind on", or /what-do.
---

# what-do

One pass over every place work hides. Two tables come out: **drift** (Linear
tickets whose state disagrees with what actually happened, each with the change
that fixes it) and **owed** (everything someone is waiting on you for). The
report pass is read-only, and Linear drift is fixed after the report is shown
(see "Acting on rows"). Owed rows are never posted without approval.

## 0. Setup

- `<cutoff>` is today minus 21 days unless the user names a window.
- Identity: Linear `whoami` gives your name and email. The Slack search tool
  description states your Slack user ID (`<self>`); if it does not, use
  `slack_search_users` with that email. `prs.sh` resolves your GitHub login.
- `<keys>`: Linear `list_teams`, team keys joined with commas (`ENG,INFRA`).
  They keep `us-east-1` and `SHA-256` out of the ticket columns.
- Read `~/.config/what-do/ignore.txt` (items the user dismissed) and
  `~/.config/what-do/local.md` (personal extra sources and rules; run them as
  part of this pass). A missing file means nothing extra.

Sources 1–5 are independent: issue their calls in parallel, and finish all of
them before reporting. A source whose connector is not connected is
**skipped**, never clean — say which in the source lines.

## 1. GitHub

```bash
<skill-dir>/prs.sh <cutoff> <keys>
```

Draft PRs are never included: not in review requests, reply threads, or Your
PRs. Do not add a draft back in by hand when reporting. Three markdown tables
come back:

- **Waiting on your review**: open review requests, direct or via a team.
- **Waiting on your reply**: one row per unresolved thread or PR conversation
  where someone else had the last word.
- **Your PRs**: open, plus merged since `<cutoff>` when they touch a ticket,
  with the Linear tickets each one touches. A bare ID **closes** the ticket on
  merge (it is in the branch or title, or follows a closing word such as
  `Fixes`); `(ref)` only links it.

It searches every repo on the `gh` default host. Run it again with
`GH_HOST=<host>` for each other host you work on. Env knobs:
`WHAT_DO_NARROW='["owner/repo"]'` drops team requests and threads on others'
PRs in noisy repos; `WHAT_DO_BOTS` overrides the non-App bot logins to skip.

## 2. Linear

- `list_issues` with `assignee: "me"`, `limit: 250`, `fields: ["title",
  "status","statusType","updatedAt","dueDate","priority","project","team",
  "url","gitBranchName"]`. Keep `statusType` in `triage` / `unstarted` /
  `started`. `backlog` is parked, not forgotten.
- `get_notifications` with `unreadOnly: true`. Keep comments, mentions and
  assignments; drop status changes and project adds, which are someone else's
  activity, not your debt.
- `get_issue` with `fields: ["statusType","attachments","updatedAt"]` for
  each `started` ticket that no PR in **Your PRs** touches, and for each ticket
  an open PR of yours touches that is not in your list. Attachments show linked
  PRs in every repo, by anyone, of any age.

## 3. Slack

Slack search has no `OR` grouping: `("a" OR "b")` returns nothing. Run one
phrase per query.

- Mentions: keyword `<@<self>>`, filter `after:<cutoff>`.
- Promises, each its own query with filter `from:<@<self>> after:<cutoff>`:
  `"I'll"`, `"will do"`, `"on it"`, `"follow up"`, `"circle back"`,
  `"tomorrow"`, `"next week"`.

Search context is a starting point, never the answer. Before any Slack ask or
promise becomes an owed row, settle it:

- Read the full thread with `slack_read_thread`, not just the search snippet.
  A reply from `<self>` anywhere in the thread, or later in the channel on the
  same topic, means it is answered: drop the row.
- Follow every GitHub link in the thread, not only the first. For each PR,
  run `gh pr view <n> -R <repo> --json state,reviews,comments` and read the
  reviews and comments. A merged or closed PR settles the ask. An open PR
  where `<self>` already left a review or a comment after the ask also settles
  it. Do not flag a thread that these checks answer.
- A "deploy" or "ship" ask gets checked against later merges and deploy runs
  after the message date (`gh pr list --state merged`, `gh run list`).
- A "deploy" or "ship" ask gets checked against later merges and deploy runs
  after the message date (`gh pr list --state merged`, `gh run list`).

Flag a thread only when the last message is someone else's and still needs
`<self>`, or when a promise has no later evidence after these checks.

Every Slack row keeps its permalink. Search results print a `Permalink:` line
per message; carry that URL into the row's Link cell and into any Sources
mention. A row without a permalink is not reportable: fetch the message again
(`slack_read_thread` or a narrower search) to get one.

## 4. Meeting notes

- Drive `search_files`, `excludeContentSnippets: true`:
  `(title contains 'Meeting Summary' or title contains 'Notes by Gemini' or
  title contains 'meeting notes' or title contains 'transcript') and
  modifiedTime > '<cutoff>T00:00:00Z'`.
- `read_file_content` on each hit. Take Action Items lines naming you, and
  "`<your name>` will ..." lines anywhere.

## 5. Vanta

Query Vanta directly; its digest email lags and bundles other people's work.

- `listTests` with `ownedByMe: true`, `statusFilter: ["NEEDS_REMEDIATION",
  "OVERDUE","DUE_SOON"]`.
- `listVantaTasks` with `statuses: ["OPEN"]`.
- `listEvidenceRequests` with the same `statusFilter` and `includeOwner: true`;
  keep the ones you own.

A failing test is often the shadow of work already ticketed. Name the ticket
that covers it, or say nothing does.

## 6. Reconcile

Join every source on ticket ID, then on topic (search `list_issues` with
`query` for items that carry no ID). Each mismatch is one drift row:

- **shipped**: ticket active, a PR that closes it merged, no open PR on it from
  anyone. Change: move to the team's done state.
- **partial**: ticket active, only `(ref)` PRs merged, none open. Change:
  `verify` whether it is done or what is left.
- **moving**: ticket in triage or unstarted, an open PR of yours touches it.
  Change: move to In Progress (In Review if the team has it and review is
  requested).
- **stale**: ticket `started`, no open PR, no update in 7 days. Change: a status
  comment, or move it back to Todo.
- **overdue**: `dueDate` in the past. Change: a new date, or a comment saying
  why.
- **untracked**: an open PR of yours with no ticket, or a Slack promise or
  action item no ticket covers. Change: link an existing ticket, or create one.
- **premature**: ticket done or canceled, but an open PR still closes it.
  Change: `verify` whether to reopen it or retarget the PR.

GitHub reply rows are settled by your own review activity too. A "waiting on
your reply" row is answered when `<self>`'s latest review on that PR is
`CHANGES_REQUESTED` or `COMMENTED` and was submitted after the other person's
last message. Check `gh pr view <n> -R <repo> --json reviews` before emitting
the row, and drop it if it is answered.

When the user says a row is done, or "don't ask again", that is final for this
item. Append it to `ignore.txt` with the dismiss format in the Acting section
right away, and do not re-raise it in later runs unless the user reopens it.

Before calling a promise unkept, look for an untracked merged PR that settled
it: `gh search prs --author @me --merged ">=<cutoff>" <keywords>`. Check
`attachments` before any status change: a ticket with another open PR anywhere
is not shipped.

Everything else someone is waiting on is an owed row: review requests, reply
threads, unanswered Slack asks, unread Linear comments, untracked Vanta items.
One row per obligation: a Slack promise that has a ticket lives on the ticket's
row; a Slack "can you review #123" lives on that PR's review row. Split a
message that asks for several things into one row per thing.

`verify` means the checks in section 3 ran and could not settle the row. Name
the check that failed in the Status cell. Never emit `verify` for something one
tool call would settle; run the call first.

Leave out anything matching `ignore.txt` by meaning, not exact wording.

## Output

The report is exactly this, in this order, and nothing else:

1. A `## Linear drift` heading, then its table written as raw markdown, not
   inside a code fence.
2. A `## Owed` heading, then its table, also raw markdown.
3. A `## Sources` heading, then one bullet per source: `clean`, or
   `skipped: <why>`, plus any note on dropped items (settled, ignored, old
   threads). Put every dropped-item note here, never in a paragraph. Every
   Slack, GitHub, Linear, Drive, Vanta or Datadog item named in a bullet is a
   markdown link to its URL, the same as in the tables.

Header rows, exact (five columns each, no more):

```
| # | Ticket | Linear | Reality | Change |
| # | What you owe | Who | Age | Status |
```

Width is the failure mode. The user's terminal is narrow, about 60 characters.
A table wider than that renders as stacked `Key: value` lines, which is not a
table, and this has happened on every run. So each table row must stay under
about 55 characters, counting the visible text only, plus pipes. Count each
row before you emit it.

- Drift `Ticket` is the ID plus one word, as a link: `[INFRA-247](<url>)`.
  `Linear` is the state name. `Reality` is at most 20 characters, `Change` at
  most 16. Untracked rows with no ID link the PR as the ticket cell.
- Owed `What you owe` is the obligation with its link folded in as the text:
  `[Review #3867](<pr url>)` or `[Mailpit hostname](<slack permalink>)`. Keep it
  at most 30 characters including the link text. There is no Source or Link
  column: GitHub and Slack are named in the What cell when it is not obvious.
  `Who` is one first name. `Age` is `13d` or `today`. `Status` is `open`,
  `pending`, or `verify`.
- If a cell runs long, cut words. Never add a column to hold the overflow.

Rules that stop drift from the format:

- No prose before the first heading or between sections. No summary, no
  "next step" line, no "dropped as settled" paragraph. The next-step line,
  when there is one, goes after the Sources bullets as a single sentence.
- Each row is one line, one obligation. Cells hold short phrases; put long
  reasons in the Reality or Status cell, never in a sentence outside the table.
- `#` runs as one sequence across both tables, so "apply 2" or "do 7" names one
  row. Owed rows go oldest first.
- `Status` is `open`, `pending` (waiting on someone else's step), or `verify`
  when the section 3 and 6 checks ran and could not settle it. Rows the checks
  settled do not appear. Never guess that something shipped.
- A table with no rows prints `None.` under its heading, still as a heading
  plus a line, never omitted.

## Acting on rows

Act on rows from the most recent report in this session; re-run the source
first if it may have changed.

- **Linear drift is always fixed right after the drift table is shown.** Do not
  wait for an "apply" message. For each drift row, settle the `verify` part with
  one tool call (`get_issue` attachments, `gh pr view`, or the Slack thread),
  then apply the state change with `save_issue` if the check confirms it. A row
  the checks cannot settle stays unchanged and is named in the Sources section
  with the check that failed. A row whose `Change` is a new ticket, a comment or
  a PR link is drafted in chat, then saved with `save_issue` once the
  drafted text is shown in the same reply.
- **Owed rows and Slack or PR replies** are never posted automatically. Draft
  them in chat, one point per message, a line or two each. Post only after the
  user approves that batch.
- **Slack replies, PR comments, reviews**: draft in chat, one point per message,
  a line or two each. Post only after the user approves that batch.
- **Dismiss** ("ignore 4"): append `YYYY-MM-DD  <one-line description>` to
  `~/.config/what-do/ignore.txt`, creating it if needed.
