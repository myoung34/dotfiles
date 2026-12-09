# Input: slurped `gh api graphql --paginate` search pages (see prs.sh).
# Args: $me login, $teams ["org/slug"], $bots [login], $narrow ["owner/repo"],
#       $keys [Linear team key] (empty = keep every ID-shaped token).
def ago($t): ((now - ($t|fromdate))/86400|floor) as $d
  | if $d < 1 then "today" else "\($d)d" end;
def nobots: map(select(.author.__typename != "Bot" and (.author.login as $a | $bots|index($a)|not)));
def ref: "[\(.repository.nameWithOwner|split("/")[1])#\(.number)](\(.url))";
def keep: select(($keys|length)==0 or (split("-")[0] as $k | $keys|index($k)));
def ids: [scan("\\b[A-Za-z][A-Za-z0-9]{1,9}-[0-9]{1,6}\\b") | ascii_upcase | keep];
# Branch/title IDs and body IDs after a Linear closing word close the ticket on
# merge; any other body mention only links it, marked "(ref)".
def tickets: (.body // "") as $body
  | ([.title, .headRefName] | join(" ") | ids)
  + [$body | scan("(?i)\\b(?:close[sd]?|closing|fix(?:e[sd])?|fixing|resolve[sd]?|resolving|complete[sd]?|completing)\\b[:\\s]+([a-z][a-z0-9]{1,9}-[0-9]{1,6})")[0] | ascii_upcase | keep]
  | unique as $closes
  | ($body | ids | unique) - $closes | map("\(.) (ref)")
  | ($closes + .) | sort | if length==0 then "none" else join(", ") end;
def table($head): if length==0 then "None.\n"
  else "\n| \($head|join(" | ")) |\n|\($head|map("---")|join("|"))|\n" + join("\n") + "\n" end;

[.[].data.search.nodes[] | select(.author.login as $a | ($bots|index($a))|not)]
| unique_by(.url) as $prs
| [$prs[] | select(.state=="OPEN" and (.isDraft|not))] as $open

| [ $open[] | select(.author.login != $me) | . as $pr
    | ($narrow|index($pr.repository.nameWithOwner)) as $quiet
    | .reviewRequests.nodes[].requestedReviewer
    | "\(.organization.login // "")/\(.slug // "")" as $team
    | if .__typename=="User" and .login==$me then "you (direct)"
      elif .__typename=="Team" and ($quiet|not) and ($teams|index($team)) then "@\($team) team"
      else empty end
    | "| \($pr|ref) | \($pr.title[0:60]) | \($pr.author.login) | \(ago($pr.createdAt)) | \(.) |"
  ] as $reviews

| [ $open[] | . as $pr
    | select(($narrow|index($pr.repository.nameWithOwner)|not) or $pr.author.login==$me
             or ([$pr.reviewRequests.nodes[].requestedReviewer.login]|index($me)))
    | ( [ .reviewThreads.nodes[] | select(.isResolved|not)
          | .path as $path | (.comments.nodes|nobots) as $cs
          | {what:"thread on \($path|split("/")|last)", cs:$cs} ]
      + [ {what:"PR conversation",
           cs:(([.comments.nodes[]] + [.reviews.nodes[] | select((.body|length)>0 or .state=="CHANGES_REQUESTED")])
               | nobots | sort_by(.createdAt))} ] )[]
    | select(.cs|length>0) | .cs[-1] as $last
    | select(($pr.author.login==$me) or (.cs|map(.author.login)|index($me)) or ($last.body|test("@"+$me+"\\b")))
    | select($last.author.login != $me)
    | "| \($pr|ref) | \($pr.author.login) | \(.what) | \($last.author.login) | \(ago($last.createdAt)) | "
      + (if ($last.body|test("@"+$me+"\\b")) then "you (@mentioned)"
         elif ($pr.author.login==$me) then "you (your PR)" else "you (you commented)" end)
      + " | [link](\($last.url)) |"
  ] as $replies

| [ $prs | map(select(.author.login==$me and (.isDraft|not))) | sort_by(.state != "OPEN", .createdAt)[]
    | tickets as $t
    | select(.state=="OPEN" or $t!="none")  # untracked merged work is not drift
    | "| \(ref) | \(.title[0:60]) | "
      + (if .state=="MERGED" then "merged \(.mergedAt[0:10])"
         elif .reviewDecision then "open, \(.reviewDecision|ascii_downcase|gsub("_";" "))"
         else "open" end)
      + " | \($t) |"
  ] as $mine

| "## Waiting on your review\n" + ($reviews|table(["PR","Title","Author","Open","Requested of"]))
+ "\n## Waiting on your reply\n" + ($replies|table(["PR","Author","What","Last word","Waiting","Needs","Link"]))
+ "\n## Your PRs\n" + ($mine|table(["PR","Title","State","Linear tickets"]))
