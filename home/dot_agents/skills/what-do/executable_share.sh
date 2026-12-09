#!/usr/bin/env bash
# Print a paste-ready prompt that installs this skill for someone else.
# Personal config (~/.config/what-do/) stays out. Usage: ./share.sh | pbcopy
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)

cat <<'TXT'
Install the `what-do` skill for me. It reconciles Linear with reality and lists
everything I owe: PR reviews and replies, Slack promises and asks, meeting
action items, and stale or shipped Linear tickets. It proposes Linear changes
and only applies the ones I approve.

1. Create `~/.claude/skills/what-do/` and write each file below into it,
   byte for byte. Make `prs.sh` and `test.sh` executable.
2. Run `~/.claude/skills/what-do/test.sh` and confirm it prints `PASS`.
3. Check what it needs and tell me what is missing: `gh` logged in to our
   GitHub host (`gh auth status`), `jq`, and the Linear, Slack and Google Drive
   connectors (Vanta optional).
4. Personal tweaks go in `~/.config/what-do/local.md` (extra sources, rules,
   noisy repos) and `~/.config/what-do/ignore.txt` (dismissed items). Both are
   optional; don't create them unless I ask.

Then I run it with `/what-do`.
TXT

for f in SKILL.md prs.sh prs.jq test.sh; do
  printf '\n### `%s`\n\n````%s\n' "$f" "$([ "${f##*.}" = md ] && echo md || { [ "${f##*.}" = jq ] && echo jq || echo bash; })"
  cat "$dir/$f"
  printf '````\n'
done
