#!/usr/bin/env bash
# PreToolUse guard: any command that publishes to GitHub needs an explicit user confirmation.
# Pure bash on purpose: on Windows `python3` is often the Microsoft Store stub, which exits
# non-zero and would silently disable the guard.
set -u
input=$(cat)

publish='gh(\.exe)?[[:space:]]+(pr[[:space:]]+(create|comment|edit|close|reopen|review|merge|ready)|issue[[:space:]]+(create|comment|edit|close))'
api='gh(\.exe)?[[:space:]]+api[[:space:]].*(/replies|esolveReviewThread|mutation|(-X|--method)[[:space:]=]*(POST|PUT|PATCH|DELETE))'

if [[ $input =~ $publish || $input =~ $api ]]; then
  printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"Este comando publica en GitHub y lo ven otras personas. Confirma que el texto es EXACTAMENTE el que aprobaste."}}'
fi
exit 0
