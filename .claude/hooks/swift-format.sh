#!/bin/bash
# PostToolUse hook: run `swift format` on the one .swift file Claude just wrote or edited,
# using the project's .swift-format. Reports only that file's results.
# Reformatted: tells Claude to re-read the file. Lint findings left: exit 2 feeds them back.
command -v jaq >/dev/null || { echo 'swift-format hook: jaq not found' >&2; exit 1; }
f=$(jaq -r '.tool_input.file_path // .tool_response.filePath // empty')
case "$f" in *.swift) ;; *) exit 0 ;; esac
[ -f "$f" ] || exit 0
before=$(shasum "$f")
if ! err=$(swift format format -i "$f" 2>&1); then
  printf 'swift format could not format %s:\n%s\n' "$f" "$err" >&2
  exit 2
fi
lint=$(swift format lint "$f" 2>&1)
if [ -n "$lint" ]; then
  printf 'swift format lint found issues in %s:\n%s\n' "$f" "$lint" >&2
  exit 2
fi
if [ "$before" != "$(shasum "$f")" ]; then
  jaq -n --arg f "$f" '{hookSpecificOutput: {hookEventName: "PostToolUse",
    additionalContext: ("swift format reformatted " + $f + "; read it again before editing it.")}}'
fi
exit 0
