#!/usr/bin/env bash
# Runs prs.jq on a fixture and checks each table. Usage: ./test.sh
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)

fixture='[{"data":{"search":{"nodes":[
 {"number":1,"title":"Add thing","url":"u1","createdAt":"2026-10-01T00:00:00Z","isDraft":false,"state":"OPEN","mergedAt":null,
  "headRefName":"bob/eng-9-thing","body":"","repository":{"nameWithOwner":"acme/api"},"author":{"login":"bob"},
  "reviewRequests":{"nodes":[{"requestedReviewer":{"__typename":"User","login":"me"}}]},
  "comments":{"nodes":[]},"reviews":{"nodes":[]},
  "reviewThreads":{"nodes":[
    {"isResolved":false,"path":"a/x.go","comments":{"nodes":[{"author":{"login":"me"},"createdAt":"2026-10-02T00:00:00Z","url":"t1","body":"why?"},{"author":{"login":"bob"},"createdAt":"2026-10-03T00:00:00Z","url":"t2","body":"because"}]}},
    {"isResolved":false,"path":"a/y.go","comments":{"nodes":[{"author":{"login":"bob"},"createdAt":"2026-10-02T00:00:00Z","url":"t3","body":"hm"},{"author":{"login":"me"},"createdAt":"2026-10-03T00:00:00Z","url":"t4","body":"done"}]}}]}},
 {"number":2,"title":"Team ask","url":"u2","createdAt":"2026-10-01T00:00:00Z","isDraft":true,"state":"OPEN","mergedAt":null,
  "headRefName":"x","body":"","repository":{"nameWithOwner":"acme/web"},"author":{"login":"amy"},
  "reviewRequests":{"nodes":[{"requestedReviewer":{"__typename":"Team","slug":"infra","organization":{"login":"acme"}}}]},
  "comments":{"nodes":[]},"reviews":{"nodes":[]},"reviewThreads":{"nodes":[]}},
 {"number":3,"title":"Noisy team ask","url":"u3","createdAt":"2026-10-01T00:00:00Z","isDraft":false,"state":"OPEN","mergedAt":null,
  "headRefName":"x","body":"","repository":{"nameWithOwner":"acme/quiet"},"author":{"login":"amy"},
  "reviewRequests":{"nodes":[{"requestedReviewer":{"__typename":"Team","slug":"infra","organization":{"login":"acme"}}}]},
  "comments":{"nodes":[]},"reviews":{"nodes":[]},"reviewThreads":{"nodes":[]}},
 {"number":4,"title":"Bump x","url":"u4","createdAt":"2026-10-01T00:00:00Z","isDraft":false,"state":"OPEN","mergedAt":null,
  "headRefName":"x","body":"","repository":{"nameWithOwner":"acme/api"},"author":{"login":"dependabot"},
  "reviewRequests":{"nodes":[{"requestedReviewer":{"__typename":"User","login":"me"}}]},
  "comments":{"nodes":[]},"reviews":{"nodes":[]},"reviewThreads":{"nodes":[]}},
 {"number":5,"title":"Ship it","url":"u5","createdAt":"2026-10-01T00:00:00Z","isDraft":false,"state":"MERGED","mergedAt":"2026-10-20T00:00:00Z",
  "headRefName":"me/infra-12-ship","body":"Fixes ENG-7. Part of INFRA-91. Uses SHA-256.","repository":{"nameWithOwner":"acme/api"},"author":{"login":"me"},
  "reviewRequests":{"nodes":[]},"comments":{"nodes":[]},"reviews":{"nodes":[]},"reviewThreads":{"nodes":[]}},
 {"number":6,"title":"Untracked","url":"u6","createdAt":"2026-10-01T00:00:00Z","isDraft":false,"state":"OPEN","mergedAt":null,
  "headRefName":"me/tweak","body":"","repository":{"nameWithOwner":"acme/api"},"author":{"login":"me"},
  "reviewRequests":{"nodes":[]},"comments":{"nodes":[{"author":{"login":"amy"},"createdAt":"2026-10-04T00:00:00Z","url":"c1","body":"lgtm?"},{"author":{"login":"autofix","__typename":"Bot"},"createdAt":"2026-10-05T00:00:00Z","url":"c2","body":"fixed lint"}]},"reviews":{"nodes":[]},"reviewThreads":{"nodes":[]}}
,
 {"number":7,"title":"Chore","url":"u7","createdAt":"2026-10-01T00:00:00Z","isDraft":false,"state":"MERGED","mergedAt":"2026-10-21T00:00:00Z",
  "headRefName":"me/chore","body":"","repository":{"nameWithOwner":"acme/api"},"author":{"login":"me"},
  "reviewRequests":{"nodes":[]},"comments":{"nodes":[]},"reviews":{"nodes":[]},"reviewThreads":{"nodes":[]}}
]}}}]'

out=$(jq -r -s -f "$dir/prs.jq" --arg me me --argjson teams '["acme/infra"]' \
  --argjson bots '["dependabot"]' --argjson narrow '["acme/quiet"]' \
  --argjson keys '["ENG","INFRA"]' < <(jq -c '.[]' <<<"$fixture"))

fail=0
has()  { grep -qF -- "$1" <<<"$out" || { echo "FAIL missing: $1"; fail=1; }; }
lacks(){ ! grep -qF -- "$1" <<<"$out" || { echo "FAIL unexpected: $1"; fail=1; }; }

has   '| [api#1](u1) | Add thing | bob |'          # direct review request
has   'you (direct)'
lacks 'web#2'                                      # draft PR: never listed
lacks '@acme/infra team'                           # only requested on the draft
lacks 'quiet#3'                                    # team request in narrow repo
lacks 'api#4'                                      # bot PR
has   'thread on x.go'                             # bob had the last word
lacks 'thread on y.go'                             # I had the last word
has   '| [api#6](u6) | me | PR conversation | amy |' # comment on my PR
has   '| [api#5](u5) | Ship it | merged 2026-10-20 | ENG-7, INFRA-12, INFRA-91 (ref) |'
has   '| [api#6](u6) | Untracked | open | none |'
lacks 'SHA-256'                                    # not a Linear team key
lacks 'api#7'                                      # merged, no ticket: not drift
lacks 'ENG-9'                                      # not my PR

[ "$fail" = 0 ] && echo PASS || { echo "$out"; exit 1; }
