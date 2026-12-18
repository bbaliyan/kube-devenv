#!/usr/bin/env bash
# Run ShellCheck and shfmt on the given shell files. Both tools read the dialect
# from each file's shebang or extension. shfmt takes its style from .editorconfig.
# Usage: shell.sh <file>...
set -euo pipefail

if [ "$#" -eq 0 ]; then
  echo "usage: shell.sh <file>..." >&2
  exit 2
fi
# Only explicit files: a directory or an empty name must not widen what is checked.
for file in "$@"; do
  if [ "$file" = "-" ] || [ ! -f "$file" ]; then
    echo "shell.sh: not a file: '$file'" >&2
    exit 2
  fi
done

status=0
shellcheck -S warning -- "$@" || status=1
shfmt -d -- "$@" || status=1
exit "$status"
