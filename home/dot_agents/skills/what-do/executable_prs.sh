#!/usr/bin/env bash
# Report, across every repo on the gh host: PRs waiting on your review, threads
# waiting on your reply, your open PRs, and your recently merged PRs that
# close or reference a Linear ticket.
# Usage: prs.sh <cutoff YYYY-MM-DD> [LINEAR,TEAM,KEYS]
set -euo pipefail
dir=$(cd "$(dirname "$0")" && pwd)
cutoff=${1:?usage: prs.sh <cutoff YYYY-MM-DD> [TEAM,KEYS]}
keys=$(jq -cn --arg k "${2:-}" '$k | split(",") | map(select(length>0))')

me=$(gh api user --jq .login)
teams=$(gh api user/teams --paginate --jq '.[] | "\(.organization.login)/\(.slug)"' | jq -Rsc 'split("\n") | map(select(length>0))')
bots=${WHAT_DO_BOTS:-'["claude","codex-review","github-actions","review-signoff","dependabot","renovate"]'}
# Repos where team review requests and threads on others' PRs are noise.
narrow=${WHAT_DO_NARROW:-'[]'}

read -r -d '' QUERY <<'GQL' || true
query($q:String!,$endCursor:String) {
  search(query:$q, type:ISSUE, first:50, after:$endCursor) {
    pageInfo { hasNextPage endCursor }
    nodes { ... on PullRequest {
      number title url createdAt isDraft state mergedAt headRefName body reviewDecision
      repository { nameWithOwner }
      author { login }
      reviewRequests(first:20) { nodes { requestedReviewer { __typename ... on User { login } ... on Team { slug organization { login } } } } }
      comments(last:40) { nodes { author { login __typename } createdAt url body } }
      reviews(last:40) { nodes { author { login __typename } state createdAt url body } }
      reviewThreads(first:60) { nodes { isResolved path comments(first:40) { nodes { author { login __typename } createdAt url body } } } }
    } }
  }
}
GQL

for q in "is:open review-requested:$me" "is:open involves:$me" "author:$me merged:>=$cutoff"; do
  gh api graphql --paginate -f q="is:pr archived:false $q" -f query="$QUERY"
done |
jq -r -s -f "$dir/prs.jq" --arg me "$me" --argjson teams "$teams" \
  --argjson bots "$bots" --argjson narrow "$narrow" --argjson keys "$keys"
