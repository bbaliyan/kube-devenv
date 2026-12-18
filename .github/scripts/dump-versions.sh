#!/usr/bin/env bash
# dump-versions.sh — print a markdown table of every bundled tool's raw
# version output. Run *inside* the built image (piped in via stdin, not
# executed on the host) so it reports the versions actually installed,
# not just what the Dockerfile's ARGs intended.
set -euo pipefail

row() {
  local tool="$1"
  shift
  printf '| %s | `%s` |\n' "${tool}" "$("$@" 2>&1 | head -1 | tr -d '\r')"
}

# row_grep <tool> <pattern> <cmd...> — like row(), but greps for the first
# matching line instead of assuming the version is on line 1.
row_grep() {
  local tool="$1" pattern="$2"
  shift 2
  printf '| %s | `%s` |\n' "${tool}" "$(grep -m1 -E "${pattern}" < <("$@" 2>&1) | tr -d '\r' | sed 's/^ *//')"
}

echo "| Tool | Version |"
echo "|---|---|"
row "tofu" tofu version
row "terragrunt" terragrunt --version
row "kubectl" kubectl version --client
row "kubectl-ate" kubectl ate --version
row "helm" helm version
row "aws" aws --version
row "sops" sops --version
row "age" age --version
row "gitleaks" gitleaks version
row "trivy" trivy --version
row "tflint" tflint --version
row "terraform-docs" terraform-docs --version
row "yamlfmt" yamlfmt --version
row "shfmt" shfmt --version
row "ruff" ruff --version
row "ty" ty --version
row "uv" uv --version
row "actionlint" actionlint -version
row "fzf" fzf --version
row "bats" bats --version
row "session-manager-plugin" session-manager-plugin --version
row "ansible-core" ansible --version
row "ansible-lint" ansible-lint --version
row "boto3" python3 -c 'import boto3; print(boto3.__version__)'
row_grep "amazon.aws" "^amazon\.aws" ansible-galaxy collection list amazon.aws
row_grep "ansible.windows" "^ansible\.windows" ansible-galaxy collection list ansible.windows
row_grep "ansible.posix" "^ansible\.posix" ansible-galaxy collection list ansible.posix
