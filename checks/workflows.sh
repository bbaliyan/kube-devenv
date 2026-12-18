#!/usr/bin/env bash
# Run actionlint on the given GitHub Actions workflow files. actionlint also
# runs ShellCheck on their `run:` scripts.
# Usage: workflows.sh <file>...
set -euo pipefail

if [ "$#" -eq 0 ]; then
  echo "usage: workflows.sh <file>..." >&2
  exit 2
fi
# Only explicit files: a directory or an empty name must not widen what is checked.
for file in "$@"; do
  if [ "$file" = "-" ] || [ ! -f "$file" ]; then
    echo "workflows.sh: not a file: '$file'" >&2
    exit 2
  fi
done

exec actionlint -- "$@"
