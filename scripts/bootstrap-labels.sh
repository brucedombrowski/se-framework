#!/usr/bin/env bash
# Create the GitHub issue labels this framework's interaction log depends on.
#
# Technical data management (phases/cross-cutting/technical-data-management.md)
# treats GitHub issues as the structured
# record of every human directive, agent deliverable, and decision. That record
# is only queryable if the label vocabulary exists. Run this once per project
# that adopts the framework.
#
# Usage:  ./scripts/bootstrap-labels.sh [owner/repo]
#         (defaults to the repo in the current directory)
#
# Requires: bash 3.2+, gh (authenticated).
# Exit:   0 every label was created or updated; otherwise the exit code of
#         the gh call that failed (the script stops at the first failure).

set -euo pipefail

REPO="${1:-}"
ARGS=()
[ -n "$REPO" ] && ARGS=(--repo "$REPO")

# macOS ships bash 3.2 as /bin/bash, where expanding an empty array as
# "${ARGS[@]}" trips `set -u` with "ARGS[@]: unbound variable". Bash 4.4+ made
# that safe, so the plain form works everywhere except the default path for
# anyone bootstrapping a project on a stock Mac. "${ARGS[@]+"${ARGS[@]}"}"
# expands to nothing when the array is empty and to its elements otherwise,
# preserving each as one word.

# label|color|description
LABELS=(
  "human-prompt|1D76DB|Human directive to an agent"
  "agent-output|0E8A16|Agent findings or deliverables"
  "decision|5319E7|Design or process decision with rationale"
  "critical|B60205|Severity: blocks progress"
  "minor|FEF2C0|Severity: non-blocking"
  "needs-input|D93F0B|Waiting on a human answer before work can continue"
)

for entry in "${LABELS[@]}"; do
  IFS='|' read -r name color desc <<< "$entry"
  if gh label create "$name" --color "$color" --description "$desc" "${ARGS[@]+"${ARGS[@]}"}" 2>/dev/null; then
    echo "created  $name"
  else
    gh label edit "$name" --color "$color" --description "$desc" "${ARGS[@]+"${ARGS[@]}"}" >/dev/null
    echo "updated  $name"
  fi
done

echo
echo "Audit queries now available, e.g.:"
echo "  gh issue list --label human-prompt"
echo "  gh issue list --label decision --state all"
echo "  gh issue list --label needs-input      # blocked on a human answer"
