#!/bin/bash
# Stop hook: once the session has changed a .swift file, keep Claude from ending a turn
# while `swift build`, `swift test` or the lint fails.
# Failure: exit 2 feeds the output back. After 3 blocks in a row, lets the turn end and
# tells the user instead, so an unfixable failure cannot loop forever.
command -v jaq >/dev/null || { echo 'stop-check hook: jaq not found' >&2; exit 1; }
input=$(cat)
session=$(jaq -r '.session_id' <<<"$input")
repo() { git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null; }
# After EnterWorktree, $CLAUDE_PROJECT_DIR still points to the main checkout and only cwd
# follows the worktree. If cwd has left this repository (cd into an added directory), use
# the last cwd in the transcript that was inside it.
transcript=$(jaq -r '.transcript_path' <<<"$input")
project=$(repo "$CLAUDE_PROJECT_DIR")
dir=
while IFS= read -r d; do
  if [ "$(repo "$d")" = "$project" ]; then
    dir=$d
    break
  fi
done < <(
  jaq -r '.cwd' <<<"$input"
  tail -r "$transcript" 2>/dev/null |
    jaq -Rr 'fromjson? | .cwd // empty' 2>/dev/null | uniq
)
dir=${dir:-$CLAUDE_PROJECT_DIR}
cd "$(git -C "$dir" rev-parse --show-toplevel)" || exit 0

# Changed means uncommitted, or committed since the session started; git also sees edits
# made through Bash. With no readable start time, check anyway.
start=$(jaq -Rr 'fromjson? | .timestamp // empty' "$transcript" 2>/dev/null | head -n 1)
if [ -n "$start" ] && [ -z "$(git status --porcelain -- '*.swift')" ] &&
  [ -z "$(git log --since="$start" --diff-merges=first-parent --name-only --format= -- '*.swift')" ]; then
  exit 0
fi

# A timed-out hook does not block, so a hung command has to fail well before the hook's
# 600s timeout. Kills the whole process tree: SwiftPM puts children in their own groups.
limited() {
  perl -e '
    sub tree { my $p = shift; (map { tree($_) } split " ", `pgrep -P $p`), $p }
    my $limit = shift;
    my $pid = fork // die;
    if (!$pid) { exec @ARGV; exit 127 }
    $SIG{ALRM} = sub { kill "KILL", tree($pid); print "\nerror: timed out after ${limit}s\n"; exit 124 };
    alarm $limit;
    waitpid $pid, 0;
    exit($? ? 1 : 0)' 240 "$@"
}

count_file=.build/stop-check-$session
# Output goes to a file: an orphaned child that escapes the kill would hold a pipe open.
log=$(mktemp)
trap 'rm -f "$log"' EXIT
failed=
for cmd in "swift build" "swift test" "swift format lint -r -s Package.swift Plugins Sources Tests"; do
  limited $cmd >"$log" 2>&1 || { failed=$cmd; break; }
done
if [ -z "$failed" ]; then
  rm -f "$count_file"
  exit 0
fi

out=$(<"$log")

count=0
if [ "$(jaq -r '.stop_hook_active' <<<"$input")" = true ]; then
  count=$(cat "$count_file" 2>/dev/null || echo 0)
fi
count=$((count + 1))
if [ "$count" -gt 3 ]; then
  jaq -n --arg m "Stop check gave up: \`$failed\` still fails in $PWD." '{systemMessage: $m}'
  exit 0
fi
mkdir -p .build
echo "$count" >"$count_file"
{
  printf '`%s` failed in %s. Fix it before finishing.\n' "$failed" "$PWD"
  echo 'Do not make it pass by deleting or disabling tests or by regenerating golden files.' \
    'If it cannot or should not be fixed now, say why in your final reply and stop.'
  if [ "$count" -eq 3 ]; then
    echo 'Last block: the turn can end next time, so state in your final reply that it still fails.'
  fi
  grep -E 'error:|recorded an issue' <<<"$out" | head -n 40
  echo ...
  tail -n 20 <<<"$out"
} >&2
exit 2
