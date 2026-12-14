#!/usr/bin/env bash
# Usage: retry-git.sh <git arguments...>
# Run a git network command, retrying when the remote is temporarily
# unavailable (e.g. Overleaf answering 503). Errors that waiting cannot fix
# (bad credentials, missing project or branch, rejected push) fail immediately.
set -uo pipefail

read -ra delays <<< "${RETRY_DELAYS:-30 60 120 300 600}"
permanent='Authentication failed|could not read (Username|Password)|error: 40[0134]|does not exist|not found|find remote ref|\[remote rejected\]'
log="$(mktemp)"
trap 'unlink "$log"' EXIT

for delay in "${delays[@]}" last; do
  # timeout: a stalled connection counts as a failed attempt.
  if LC_ALL=C timeout 120 git "$@" 2>&1 | tee "$log"; then
    exit 0
  fi
  if grep -qF '[rejected]' "$log"; then
    echo "::error::git $1 rejected: the remote branch moved during this run. The next run merges" \
         "the new commits by itself; act only if that one fails too."
    exit 1
  fi
  if grep -qE "$permanent" "$log"; then
    echo "::error::git $1 failed and retrying will not help: needs a manual fix (see log)."
    exit 1
  fi
  if [ "$delay" != last ]; then
    echo "git $1 failed, probably a temporary remote outage; retrying in ${delay}s..."
    sleep "$delay"
  fi
done

echo "::error::git $1 still failing after $((${#delays[@]} + 1)) attempts. Probably a remote outage (see log):" \
     "the next scheduled run retries by itself; act only if that one fails too."
exit 1
