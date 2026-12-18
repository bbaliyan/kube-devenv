#!/usr/bin/env bash
# Lint and check the format of the given Python files with Ruff. ty is not run
# here: type checking needs each project's own environment.
# Usage: python.sh <file>...
set -euo pipefail

if [ "$#" -eq 0 ]; then
  echo "usage: python.sh <file>..." >&2
  exit 2
fi
# Only explicit files: a directory or an empty name must not widen what is checked.
for file in "$@"; do
  if [ "$file" = "-" ] || [ ! -f "$file" ]; then
    echo "python.sh: not a file: '$file'" >&2
    exit 2
  fi
done

status=0
ruff check --no-fix --no-fix-only --no-cache -- "$@" || status=1
ruff format --no-cache --check -- "$@" || status=1
exit "$status"
