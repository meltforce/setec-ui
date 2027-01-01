#!/usr/bin/env bash
# Test for scripts/codex-gate.sh. Runs in scripts/lint. It would catch a review
# that is missing, stale, still running, has open findings or was written by
# someone else but passes as clean. The cases with a stubbed gh would catch a
# failed API call that passes.
set -uo pipefail
script="$(cd "$(dirname "$0")" && pwd)/codex-gate.sh"
fail=0

# expect <name> <want exit> <stdin> <arguments…>
expect() {
  local name=$1 want=$2 json=$3 rc
  shift 3
  "$script" "$@" <<<"$json" >/dev/null 2>&1
  rc=$?
  if [[ $rc -eq $want ]]; then
    echo "ok   $name"
  else
    echo "FAIL $name: exit $rc, want $want"
    fail=1
  fi
}

# comment <user id> <sha> <status> <has_unresolved_findings>
comment() {
  jq -cn --argjson id "$1" --arg sha "$2" --arg st "$3" --argjson open "$4" '
    {code_review: {commit_sha: $sha, has_any_findings: $open, has_unresolved_findings: $open, status: $st},
     security_review: {commit_sha: null, status: null}} as $s
    | [{user: {id: $id}, body: "<!-- codex-pull-request-review-summary -->\n<!-- codex-review-state:v1 \($s | tojson) -->\n### Codex"}]'
}

codex=199175422
expect "clean review of the head"    0 "$(comment $codex abc completed false)" verdict abc
expect "open findings"               1 "$(comment $codex abc completed true)" verdict abc
expect "review of an older commit"   2 "$(comment $codex old completed false)" verdict abc
expect "review still running"        2 "$(comment $codex abc running null)" verdict abc
expect "completed without a result"  2 "$(comment $codex abc completed null)" verdict abc
expect "marker by another author"    2 "$(comment 1 abc completed false)" verdict abc
expect "no comment"                  2 '[]' verdict abc
expect "unknown format"              2 "[{\"user\":{\"id\":$codex},\"body\":\"<!-- codex-review-state:v2 {} -->\"}]" verdict abc

newer="{\"user\":{\"id\":$codex},\"body\":\"<!-- codex-review-state:v2 {} -->\"}"
expect "newer summary, unknown format" 2 "$(comment $codex abc completed false | jq -c ". + [$newer]")" verdict abc

# A gh that prints the comments and fails after its output where comments.fails exists.
stub=$(mktemp -d)
trap 'rm -rf -- "$stub"' EXIT
cat >"$stub/gh" <<'EOF'
#!/usr/bin/env bash
cat "$(dirname "$0")/comments"
[[ ! -e "$(dirname "$0")/comments.fails" ]]
EOF
chmod +x "$stub/gh"
export PATH="$stub:$PATH" REPO=o/r PR=1 HEAD_SHA=abc DRAFT=false CODEX_GATE_TRIES=2 CODEX_GATE_PAUSE=0

comment $codex abc completed false >"$stub/comments"
expect "check: clean review"          0 "" check
touch "$stub/comments.fails"
expect "check: comments break off"    1 "" check
rm "$stub/comments.fails"
DRAFT=true
expect "check: draft"                 1 "" check
DRAFT=false
comment $codex abc completed true >"$stub/comments"
expect "check: open findings"         1 "" check
comment $codex old completed false >"$stub/comments"
expect "check: only an older review"  1 "" check
echo '[]' >"$stub/comments"
expect "check: never reviewed"        1 "" check

exit $fail
