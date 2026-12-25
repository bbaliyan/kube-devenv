#!/usr/bin/env bash
# Behaviour tests for the shared check scripts in checks/.
# Run inside the built image (all tools present) or on a host with bash and git:
# cases that need a missing tool are skipped and reported.
# No `set -e`: every case runs and failures are counted at the end.
set -uo pipefail

CHECKS_DIR="$(cd "${CHECKS_DIR:-$(dirname "$0")/../checks}" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

pass=0
fail=0
skipped=0

ok() {
  pass=$((pass + 1))
  echo "ok   $1"
}
bad() {
  fail=$((fail + 1))
  echo "FAIL $1"
}
skip() {
  skipped=$((skipped + 1))
  echo "skip $1 (needs $2)"
}

# expect <name> <exit-code> <command...>
expect() {
  local name="$1" want="$2"
  shift 2
  local out got
  out="$("$@" 2>&1)"
  got=$?
  if [ "$got" -eq "$want" ]; then
    ok "$name"
  else
    bad "$name (wanted exit $want, got $got)"
    echo "$out" | sed 's/^/     /'
  fi
}

# expect_output <name> <pattern> <command...>: output must match the pattern
expect_output() {
  local name="$1" pattern="$2"
  shift 2
  local out
  out="$("$@" 2>&1)"
  if grep -qE "$pattern" <<<"$out"; then
    ok "$name"
  else
    bad "$name (output lacks /$pattern/)"
    echo "$out" | sed 's/^/     /'
  fi
}

new_repo() {
  local dir="$work/$1"
  rm -rf "$dir"
  mkdir -p "$dir"
  git -C "$dir" init -q -b main
  git -C "$dir" config user.name "Test"
  git -C "$dir" config user.email "test@example.com"
  git -C "$dir" config commit.gpgsign false
  echo "$dir"
}

commit_file() { # <repo> <file> <message>
  echo "$RANDOM" >>"$1/$2"
  git -C "$1" add "$2"
  git -C "$1" commit -q -m "$3"
}

# ── commit-messages.sh ────────────────────────────────────────────────────────
cm="$CHECKS_DIR/commit-messages.sh"

repo="$(new_repo cm-good)"
commit_file "$repo" a "base"
base="$(git -C "$repo" rev-parse HEAD)"
commit_file "$repo" b "$(printf 'feat: add b\n\nSigned-off-by: Test <test@example.com>')"
expect "commit-messages: signed commit passes" 0 bash -c "cd '$repo' && '$cm' '$base'"

repo="$(new_repo cm-attr)"
commit_file "$repo" a "base"
base="$(git -C "$repo" rev-parse HEAD)"
commit_file "$repo" b "$(printf 'feat: add b\n\nSigned-off-by: Test <test@example.com>\nCo-Authored-By: Someone <x@example.com>')"
expect "commit-messages: Co-Authored-By trailer fails" 1 bash -c "cd '$repo' && '$cm' '$base'"

repo="$(new_repo cm-bot)"
commit_file "$repo" a "base"
base="$(git -C "$repo" rev-parse HEAD)"
commit_file "$repo" b "$(printf 'chore(deps): update x (#1)

Signed-off-by: Test <test@example.com>
Co-authored-by: bbaliyan-renovate[bot] <340402501+bbaliyan-renovate[bot]@users.noreply.github.com>')"
expect "commit-messages: Co-authored-by a GitHub App passes" 0 bash -c "cd '$repo' && '$cm' '$base'"

repo="$(new_repo cm-ai)"
commit_file "$repo" a "base"
base="$(git -C "$repo" rev-parse HEAD)"
commit_file "$repo" b "$(printf 'feat: add b

Signed-off-by: Test <test@example.com>
Co-Authored-By: Claude <noreply@anthropic.com>')"
expect "commit-messages: Co-Authored-By an AI assistant fails" 1 bash -c "cd '$repo' && '$cm' '$base'"

repo="$(new_repo cm-botmix)"
commit_file "$repo" a "base"
base="$(git -C "$repo" rev-parse HEAD)"
commit_file "$repo" b "$(printf 'chore(deps): update x (#1)

Signed-off-by: Test <test@example.com>
Co-authored-by: bbaliyan-renovate[bot] <340402501+bbaliyan-renovate[bot]@users.noreply.github.com>
Co-Authored-By: Claude <noreply@anthropic.com>')"
expect "commit-messages: an AI trailer next to a GitHub App trailer fails" 1 bash -c "cd '$repo' && '$cm' '$base'"

repo="$(new_repo cm-botname)"
commit_file "$repo" a "base"
base="$(git -C "$repo" rev-parse HEAD)"
commit_file "$repo" b "$(printf 'feat: add b

Signed-off-by: Test <test@example.com>
Co-authored-by: Claude [bot] <noreply@anthropic.com>')"
expect "commit-messages: a bot name with a non-GitHub address fails" 1 bash -c "cd '$repo' && '$cm' '$base'"

repo="$(new_repo cm-gen)"
commit_file "$repo" a "base"
base="$(git -C "$repo" rev-parse HEAD)"
commit_file "$repo" b "$(printf 'feat: add b\n\nSigned-off-by: Test <test@example.com>\n\nGenerated with a tool')"
expect "commit-messages: Generated with line fails" 1 bash -c "cd '$repo' && '$cm' '$base'"

repo="$(new_repo cm-nosign)"
commit_file "$repo" a "base"
base="$(git -C "$repo" rev-parse HEAD)"
commit_file "$repo" b "feat: add b"
expect "commit-messages: missing sign-off fails by default" 1 bash -c "cd '$repo' && '$cm' '$base'"
expect "commit-messages: missing sign-off passes when not required" 0 bash -c "cd '$repo' && REQUIRE_SIGNOFF=0 '$cm' '$base'"

expect_output "commit-messages: empty base skips with a message" "skip" bash -c "cd '$repo' && '$cm' ''"
expect "commit-messages: all-zero base skips" 0 bash -c "cd '$repo' && '$cm' 0000000000000000000000000000000000000000"
expect "commit-messages: a base that is not a commit fails" 1 bash -c "cd '$repo' && '$cm' deadbeefdeadbeefdeadbeefdeadbeefdeadbeef"

# ── pipeline-lint.sh ──────────────────────────────────────────────────────────
pl="$CHECKS_DIR/pipeline-lint.sh"

repo="$(new_repo pl-thin)"
mkdir -p "$repo/.github/workflows"
cat >"$repo/.github/workflows/ci.yml" <<'YAML'
jobs:
  commit:
    steps:
      - run: make test-commit BASE_REF=${{ github.event.pull_request.base.sha }}
YAML
cat >"$repo/.gitlab-ci.yml" <<'YAML'
commit:
  script:
    - make test-commit
YAML
expect "pipeline-lint: wrappers that only call make pass" 0 "$pl" "$repo"

repo="$(new_repo pl-check)"
mkdir -p "$repo/.github/workflows"
cat >"$repo/.github/workflows/ci.yml" <<'YAML'
jobs:
  commit:
    steps:
      - run: tofu fmt -check -recursive
YAML
expect_output "pipeline-lint: a check in a GitHub workflow fails and names the file" "ci.yml" "$pl" "$repo"
expect "pipeline-lint: a check in a GitHub workflow fails" 1 "$pl" "$repo"

repo="$(new_repo pl-gitlab)"
cat >"$repo/.gitlab-ci.yml" <<'YAML'
lint:
  script:
    - shellcheck scripts/*.sh
YAML
expect "pipeline-lint: a check in a GitLab file fails" 1 "$pl" "$repo"

repo="$(new_repo pl-comment)"
cat >"$repo/.gitlab-ci.yml" <<'YAML'
commit:
  script:
    # shellcheck now lives in the Makefile
    - make test-commit
YAML
expect "pipeline-lint: a comment naming a tool passes" 0 "$pl" "$repo"

repo="$(new_repo pl-ignore)"
mkdir -p "$repo/.github/workflows"
cat >"$repo/.github/workflows/build.yml" <<'YAML'
jobs:
  scan:
    steps:
      - run: trivy image example
YAML
echo ".github/workflows/build.yml" >"$repo/.pipelinelintignore"
expect "pipeline-lint: a file listed in .pipelinelintignore is skipped" 0 "$pl" "$repo"

# pipeline-lint: the Python and workflow checkers
pl_case() { # <name> <want rc> <run line>
  local dir
  dir="$(new_repo pl-line)"
  printf 'commit:\n  script:\n    - %s\n' "$3" >"$dir/.gitlab-ci.yml"
  expect "pipeline-lint: $1" "$2" "$pl" "$dir"
}
for line in "ruff check ." "ruff format --check src" "uv run ruff check" "uvx ruff@1.0.0 check" \
  "ruff --config ruff.toml check ." "make actionlint && actionlint" "ruff --no-cache check ." "python3 -m ruff check" "ty check" "uv run ty check src" "uv format --check" \
  "uv check" "uv lock --check" "uv lock --offline --check" "uv pip check" "actionlint" "/usr/local/bin/actionlint .github/workflows/ci.yml"; do
  pl_case "'$line' fails" 1 "$line"
done
for line in "make test-commit" "safety check" "uv sync --locked" "uv run make test" "make lint-actionlint" "make actionlint" \
  "pip install ruff" "echo property checker"; do
  pl_case "'$line' passes" 0 "$line"
done

# ── python.sh, shell.sh, workflows.sh ─────────────────────────────────────────
for script in python.sh shell.sh workflows.sh; do
  touch "$work/-"
  expect "$script: refuse stdin even when a dash file exists" 2 bash -c 'cd "$1" && "$2" -' _ "$work" "$CHECKS_DIR/$script"
  expect "$script: no arguments is a usage error" 2 "$CHECKS_DIR/$script"
  expect "$script: a missing file is an error" 2 "$CHECKS_DIR/$script" "$work/no-such-file"
  expect "$script: an empty name is an error" 2 "$CHECKS_DIR/$script" ""
  expect "$script: a directory is an error" 2 "$CHECKS_DIR/$script" "$work"
done

src="$work/src dir"
mkdir -p "$src"

if command -v ruff >/dev/null; then
  py="$CHECKS_DIR/python.sh"
  printf 'VALUE = 1\n' >"$src/good file.py"
  printf 'import os\n' >"$src/lint error.py"
  printf 'VALUE=1\n' >"$src/unformatted.py"
  printf 'def f() -> int:\n    return "x"\n' >"$src/type_error.py"
  expect "python: clean files with spaces pass, by relative path" 0 bash -c "cd '$src' && '$py' 'good file.py'"
  expect "python: a lint error fails" 1 bash -c "cd '$src' && '$py' 'good file.py' 'lint error.py'"
  cp "$src/lint error.py" "$work/original"
  for setting in fix fix-only; do
    echo "$setting = true" >"$src/ruff.toml"
    expect "python: $setting cannot hide lint errors" 1 "$py" "$src/lint error.py"
    expect "python: $setting leaves bytes unchanged" 0 cmp "$work/original" "$src/lint error.py"
  done
  rm "$src/ruff.toml"
  expect "python: an unformatted file fails" 1 "$py" "$src/unformatted.py"
  expect "python: a type error passes, because ty is not run" 0 "$py" "$src/type_error.py"
  expect "python: a file that is not named is not checked" 0 bash -c "cd '$src' && '$py' 'good file.py'"
else
  skip "python.sh cases" ruff
fi

if command -v shellcheck >/dev/null && command -v shfmt >/dev/null; then
  sh="$CHECKS_DIR/shell.sh"
  printf '#!/usr/bin/env bash\necho "$1"\n' >"$src/good script.sh"
  printf '#!/usr/bin/env bash\necho $1\nfor f in $(ls); do echo "$f"; done\n' >"$src/warning.sh"
  printf '#!/usr/bin/env bash\nif true; then\necho hi\nfi\n' >"$src/unformatted.sh"
  # [[ ]] is valid bash and a warning in sh, so each file keeps its own dialect.
  printf '#!/usr/bin/env bash\n[[ -n "$1" ]]\n' >"$src/bashism-bash"
  printf '#!/bin/sh\n[[ -n "$1" ]]\n' >"$src/bashism-sh"
  expect "shell: a clean file with spaces passes, by relative path" 0 bash -c "cd '$src' && '$sh' 'good script.sh'"
  expect "shell: a ShellCheck warning fails" 1 "$sh" "$src/warning.sh"
  expect "shell: an unformatted file fails" 1 "$sh" "$src/unformatted.sh"
  expect_output "shell: both tools report on one run" "SC[0-9]+" "$sh" "$src/warning.sh" "$src/unformatted.sh"
  expect_output "shell: both tools report on one run (shfmt)" "^\+" "$sh" "$src/warning.sh" "$src/unformatted.sh"
  expect "shell: the bash shebang allows [[ ]]" 0 "$sh" "$src/bashism-bash"
  expect "shell: the sh shebang does not allow [[ ]]" 1 "$sh" "$src/bashism-sh"
  printf 'root = true\n[*]\nindent_style = space\nindent_size = 2\n' >"$src/.editorconfig"
  printf '#!/usr/bin/env bash\nif true; then\n  echo hi\nfi\n' >"$src/two spaces.sh"
  expect "shell: the style comes from .editorconfig" 0 "$sh" "$src/two spaces.sh"
else
  skip "shell.sh cases" "shellcheck and shfmt"
fi

if command -v actionlint >/dev/null; then
  wf="$CHECKS_DIR/workflows.sh"
  printf 'on: push\njobs:\n  a:\n    runs-on: ubuntu-latest\n    steps:\n      - run: make x\n' >"$src/good flow.yml"
  printf 'on: push\njobs:\n  a:\n    steps:\n      - run: make x\n' >"$src/bad flow.yml"
  expect "workflows: a valid workflow with spaces passes, by relative path" 0 bash -c "cd '$src' && '$wf' 'good flow.yml'"
  expect "workflows: a job with no runs-on fails" 1 bash -c "cd '$src' && '$wf' 'good flow.yml' 'bad flow.yml'"
else
  skip "workflows.sh cases" actionlint
fi

# ── smoke.sh ──────────────────────────────────────────────────────────────────
sm="$CHECKS_DIR/smoke.sh"

printf '%s\n' 'shell|bash --version' 'git|git --version' >"$work/tools-good.txt"
expect "smoke: every tool runs" 0 env TOOLS_FILE="$work/tools-good.txt" "$sm"

printf '%s\n' 'shell|bash --version' 'ghost|no-such-tool-xyz --version' >"$work/tools-bad.txt"
expect "smoke: a missing tool fails" 1 env TOOLS_FILE="$work/tools-bad.txt" "$sm"
expect_output "smoke: the failure names the tool" "ghost" env TOOLS_FILE="$work/tools-bad.txt" "$sm"

expect "smoke: shipped tool list is non-empty" 0 test -s "$CHECKS_DIR/tools.txt"

# ── secrets.sh ────────────────────────────────────────────────────────────────
se="$CHECKS_DIR/secrets.sh"
if command -v gitleaks >/dev/null; then
  repo="$(new_repo se-clean)"
  echo "hello" >"$repo/README.md"
  git -C "$repo" add . && git -C "$repo" commit -q -m "init"
  expect "secrets: clean repo passes" 0 "$se" "$repo"

  repo="$(new_repo se-arn)"
  echo 'role = "arn:aws:iam::123456789012:role/deploy"' >"$repo/main.tf"
  git -C "$repo" add . && git -C "$repo" commit -q -m "init"
  expect "secrets: AWS account ID in an ARN fails" 1 "$se" "$repo"

  repo="$(new_repo se-json)"
  echo '{"Account": "123456789012"}' >"$repo/policy.json"
  git -C "$repo" add . && git -C "$repo" commit -q -m "init"
  expect "secrets: account ID in a JSON field fails" 1 "$se" "$repo"

  repo="$(new_repo se-url)"
  echo 'endpoint = "https://git.corp.internal/api"' >"$repo/main.tf"
  git -C "$repo" add . && git -C "$repo" commit -q -m "init"
  expect "secrets: internal URL shape fails" 1 "$se" "$repo"

  repo="$(new_repo se-allow)"
  echo 'role = "arn:aws:iam::123456789012:role/deploy"' >"$repo/docs.md"
  cat >"$repo/.gitleaks.toml" <<TOML
[extend]
path = "$CHECKS_DIR/gitleaks.toml"

[[allowlists]]
paths = ['''docs\.md''']
TOML
  git -C "$repo" add . && git -C "$repo" commit -q -m "init"
  expect "secrets: a spoke allowlist that extends the shared config passes" 0 "$se" "$repo"

  # Build the fake account ID at run time so no literal reaches a scanner.
  leak="role = \"arn:aws:iam::$(printf '%s' 1234 5678 9012 | tr -d ' '):role/x\""

  repo="$(new_repo se-other-branch)"
  echo "hello" >"$repo/README.md"
  git -C "$repo" add . && git -C "$repo" commit -q -m "init"
  git -C "$repo" checkout -q -b leaky
  echo "$leak" >"$repo/main.tf"
  git -C "$repo" add . && git -C "$repo" commit -q -m "leak"
  git -C "$repo" checkout -q -b pr main
  echo "ok" >"$repo/b.md"
  git -C "$repo" add . && git -C "$repo" commit -q -m "clean change"
  expect "secrets: a leak on another branch does not fail a PR range" 0 "$se" "$repo" main
  expect "secrets: a leak on another branch does not fail a full HEAD scan" 0 "$se" "$repo"

  repo="$(new_repo se-range)"
  echo "hello" >"$repo/README.md"
  git -C "$repo" add . && git -C "$repo" commit -q -m "init"
  echo "$leak" >"$repo/main.tf"
  git -C "$repo" add . && git -C "$repo" commit -q -m "leak"
  git -C "$repo" rm -q main.tf && git -C "$repo" commit -q -m "remove"
  expect "secrets: a leak in the PR range fails, even if a later commit removes it" 1 "$se" "$repo" HEAD~2
  expect "secrets: a clean range passes" 0 "$se" "$repo" HEAD
  expect "secrets: a leak in history fails a full HEAD scan" 1 "$se" "$repo"
  expect "secrets: an unknown base ref fails" 1 "$se" "$repo" no-such-ref

  repo="$(new_repo se-wt)"
  echo "hello" >"$repo/README.md"
  git -C "$repo" add . && git -C "$repo" commit -q -m "init"
  git -C "$repo" worktree add -q "$work/se-wt-tree" -b wt
  echo "$leak" >"$work/se-wt-tree/main.tf"
  git -C "$work/se-wt-tree" add . && git -C "$work/se-wt-tree" commit -q -m "leak"
  expect "secrets: a worktree (.git is a file) scans its history" 1 "$se" "$work/se-wt-tree" main
else
  skip "secrets: rules" gitleaks
fi

# ── helm-kubeconform.sh ───────────────────────────────────────────────────────
hk="$CHECKS_DIR/helm-kubeconform.sh"
if command -v helm >/dev/null && command -v kubeconform >/dev/null; then
  make_chart() { # <dir> <replicas>
    mkdir -p "$1/templates"
    printf 'apiVersion: v2\nname: demo\nversion: 0.1.0\n' >"$1/Chart.yaml"
    cat >"$1/templates/deploy.yaml" <<YAML
apiVersion: apps/v1
kind: Deployment
metadata:
  name: demo
spec:
  replicas: $2
  selector:
    matchLabels: {app: demo}
  template:
    metadata:
      labels: {app: demo}
    spec:
      containers:
        - name: demo
          image: example.invalid/demo:1
YAML
  }

  repo="$(new_repo hk-good)"
  make_chart "$repo/charts/demo" 1
  expect "helm-kubeconform: a valid chart passes" 0 "$hk" "$repo"

  repo="$(new_repo hk-bad)"
  make_chart "$repo/charts/demo" '"many"'
  expect "helm-kubeconform: a chart rendering an invalid object fails" 1 "$hk" "$repo"

  # Two charts, and the bad one is the last. The output names it, and kubeconform starts once, so no schema is
  # downloaded twice.
  make_chart "$repo/charts/a-good" 1
  expect_output "helm-kubeconform: the output names the chart of an invalid object" 'charts/demo/defaults.yaml - Deployment demo is invalid' "$hk" "$repo"
  mkdir -p "$work/hk-count"
  printf '#!/bin/sh\necho run >>"%s/runs"\nexec "%s" "$@"\n' "$work/hk-count" "$(command -v kubeconform)" >"$work/hk-count/kubeconform"
  chmod +x "$work/hk-count/kubeconform"
  expect "helm-kubeconform: one bad chart of two fails" 1 env PATH="$work/hk-count:$PATH" "$hk" "$repo"
  expect_output "helm-kubeconform: both charts are validated" '2 resources found in 2 files' "$hk" "$repo"
  expect_output "helm-kubeconform: kubeconform runs once for all charts" '^1$' grep -c run "$work/hk-count/runs"
  repo="$(new_repo hk-nested)"
  make_chart "$repo" 1
  make_chart "$repo/defaults.yaml" 1
  expect_output "helm-kubeconform: a nested chart with the name of a rendered file is validated" '2 resources found in 2 files - Valid: 2' "$hk" "$repo"
  expect "helm-kubeconform: MANIFEST_DIRS is checked too" 1 env MANIFEST_DIRS=manifests "$hk" "$(
    repo="$(new_repo hk-manifests)"
    make_chart "$repo/charts/demo" 1
    mkdir "$repo/manifests"
    printf 'apiVersion: v1\nkind: Service\nmetadata: {name: demo}\nspec: {ports: wrong}\n' >"$repo/manifests/service.yaml"
    echo "$repo"
  )"

  # Test values outside the chart directory (HELM_VALUES_ROOT).
  make_required_chart() { # <dir>
    make_chart "$1" 1
    printf '{{- $_ := required "image is required" .Values.image }}
' >"$1/templates/required.yaml"
    sed -i 's|image: example.invalid/demo:1|image: {{ .Values.image }}|' "$1/templates/deploy.yaml"
  }
  repo="$(new_repo hk-root-good)"
  make_required_chart "$repo/charts/demo"
  mkdir -p "$repo/tests/values/demo"
  printf 'image: example.invalid/demo:1
' >"$repo/tests/values/demo/main.yaml"
  expect "helm-kubeconform: HELM_VALUES_ROOT renders a chart with required values from its test values" 0 env HELM_VALUES_ROOT=tests/values "$hk" "$repo"
  expect "helm-kubeconform: without HELM_VALUES_ROOT the same chart cannot render" 1 "$hk" "$repo"

  # The directory that is given is the chart itself: its name still picks the test values.
  expect "helm-kubeconform: HELM_VALUES_ROOT works when the given directory is the chart" 0 env HELM_VALUES_ROOT="$repo/tests/values" "$hk" "$repo/charts/demo"

  repo="$(new_repo hk-root-bad)"
  make_required_chart "$repo/charts/demo"
  mkdir -p "$repo/tests/values/demo"
  printf 'image: example.invalid/demo:1
' >"$repo/tests/values/demo/good.yaml"
  printf 'image: ""
' >"$repo/tests/values/demo/bad.yaml"
  expect "helm-kubeconform: HELM_VALUES_ROOT fails when one test values file does not render" 1 env HELM_VALUES_ROOT=tests/values "$hk" "$repo"

  repo="$(new_repo hk-root-none)"
  make_chart "$repo/charts/demo" 1
  expect "helm-kubeconform: a chart with no files in HELM_VALUES_ROOT is rendered with its defaults" 0 env HELM_VALUES_ROOT=tests/values "$hk" "$repo"

  repo="$(new_repo hk-none)"
  expect "helm-kubeconform: a repo with no chart passes" 0 "$hk" "$repo"
else
  skip "helm-kubeconform: rendering" "helm and kubeconform"
fi

# ── argocd-removal.sh ─────────────────────────────────────────────────────────
ar="$CHECKS_DIR/argocd-removal.sh"

if command -v kubeconform >/dev/null; then
  finalizer='  finalizers:
    - resources-finalizer.argocd.argoproj.io'
  reason='    kube-stack/keep-resources-on-delete: holds the database volume claim'
  options='    argocd.argoproj.io/sync-options: Prune=false,Delete=false'

  argo() { # <file> <kind> <extra metadata lines> [apiVersion]
    cat >"$1" <<YAML
apiVersion: ${4:-argoproj.io/v1alpha1}
kind: $2
metadata:
  name: demo
  namespace: argocd
$3
spec: {}
YAML
  }

  # <name> <exit-code> <extra metadata lines>: the same case for both kinds
  removal_case() {
    local kind
    for kind in Application AppProject; do
      argo "$work/argo.yaml" "$kind" "$3"
      expect "argocd-removal: $kind $1" "$2" "$ar" "$work/argo.yaml"
    done
  }

  removal_case "with the finalizer passes" 0 "$finalizer"
  removal_case "with no finalizer fails" 1 ''
  removal_case "with only another finalizer fails" 1 '  finalizers:
    - something.else/finalizer'
  removal_case "that opts out with a reason and both sync options passes" 0 "  annotations:
$reason
$options"
  removal_case "that opts out with spaces and more sync options passes" 0 "  annotations:
$reason
    argocd.argoproj.io/sync-options: ServerSideApply=true, Delete=false, Prune=false"
  removal_case "that opts out with an empty reason fails" 1 "  annotations:
    kube-stack/keep-resources-on-delete: ' '
$options"
  removal_case "that opts out with no reason value fails" 1 "  annotations:
    kube-stack/keep-resources-on-delete:
$options"
  removal_case "with the sync options and no reason annotation fails" 1 "  annotations:
$options"
  removal_case "that opts out with no sync options fails" 1 "  annotations:
$reason"
  removal_case "that opts out with only Prune=false fails" 1 "  annotations:
$reason
    argocd.argoproj.io/sync-options: Prune=false"
  removal_case "that opts out with only Delete=false fails" 1 "  annotations:
$reason
    argocd.argoproj.io/sync-options: Delete=false"
  removal_case "with the finalizer and an opt-out fails" 1 "  annotations:
$reason
$options
$finalizer"

  local_finalizer() { printf '  finalizers:
    - resources-finalizer.argocd.argoproj.io/%s' "$1"; }
  for form in foreground background; do
    argo "$work/argo.yaml" Application "$(local_finalizer $form)"
    expect "argocd-removal: Application with the /$form finalizer passes" 0 "$ar" "$work/argo.yaml"
    argo "$work/argo.yaml" AppProject "$(local_finalizer $form)"
    expect "argocd-removal: AppProject with the /$form finalizer fails" 1 "$ar" "$work/argo.yaml"
    argo "$work/argo.yaml" AppProject "$finalizer
    - resources-finalizer.argocd.argoproj.io/$form"
    expect "argocd-removal: AppProject with the plain and the /$form finalizer fails" 1 "$ar" "$work/argo.yaml"
    removal_case "that opts out and has the /$form finalizer fails" 1 "  annotations:
$reason
$options
$(local_finalizer $form)"
  done
  removal_case "with a look-alike finalizer fails" 1 '  finalizers:
    - resources-finalizer.argocd.argoproj.io/other'

  mkdir -p "$work/argo-mixed"
  argo "$work/argo-mixed/good.yaml" Application "$finalizer"
  { printf 'apiVersion: v1\nkind: ConfigMap\nmetadata:\n  name: x\n---\n'; argo /dev/stdout Application ''; } >"$work/argo-mixed/bad.yaml"
  expect "argocd-removal: one bad Application among good ones in a directory fails" 1 "$ar" "$work/argo-mixed"

  printf 'apiVersion: v1\nkind: ConfigMap\nmetadata:\n  name: x\n' >"$work/argo-cm.yaml"
  argo "$work/argo-other.yaml" Application '' app.k8s.io/v1beta1
  argo "$work/argo.yaml" Application "$finalizer"
  cat "$work/argo.yaml" <(echo ---) "$work/argo-cm.yaml" <(echo ---) "$work/argo-other.yaml" >"$work/argo-all.yaml"
  expect "argocd-removal: other resources are ignored" 0 "$ar" "$work/argo-all.yaml"
  expect_output "argocd-removal: input with no Application or AppProject fails" "no Application or AppProject found" "$ar" "$work/argo-cm.yaml" "$work/argo-other.yaml"
  expect_output "argocd-removal: a missing path is reported as unreadable" "could not read" "$ar" "$work/no-such-dir"
  expect "argocd-removal: an input with other resources beside a good one passes" 0 "$ar" "$work/argo.yaml" "$work/argo-cm.yaml"
  : >"$work/argo-empty.yaml"
  expect_output "argocd-removal: one empty input beside a good one fails" "nothing to check in $work/argo-empty.yaml" "$ar" "$work/argo.yaml" "$work/argo-empty.yaml"
  expect_output "argocd-removal: reads standard input" "Valid: 1" bash -c '"$1" - <"$2" && "$1" - <"$2"' _ "$ar" "$work/argo.yaml"
else
  skip "argocd-removal" kubeconform
fi

# ── check-trivyignore.sh ──────────────────────────────────────────────────────
ti="$CHECKS_DIR/check-trivyignore.sh"

printf '%s\n' '# comment' '' 'CVE-2026-0001 exp:2099-01-01 reason:waiting on upstream' >"$work/ignore-good"
expect "check-trivyignore: a dated entry passes" 0 "$ti" "$work/ignore-good"

printf '%s\n' '# only a comment' >"$work/ignore-empty"
expect "check-trivyignore: a file with no entries passes" 0 "$ti" "$work/ignore-empty"

printf '%s\n' 'CVE-2026-0002 reason:no date' >"$work/ignore-nodate"
expect_output "check-trivyignore: an entry without a date fails and names it" "CVE-2026-0002" "$ti" "$work/ignore-nodate"
expect "check-trivyignore: an entry without a date fails" 1 "$ti" "$work/ignore-nodate"

printf '%s\n' 'CVE-2026-0003 exp:2020-01-01 reason:old' >"$work/ignore-expired"
expect "check-trivyignore: an expired entry fails" 1 "$ti" "$work/ignore-expired"
expect "check-trivyignore: the same entry passes before its date" 0 env TODAY=2019-12-31 "$ti" "$work/ignore-expired"

printf '%s\n' 'CVE-2026-0004 exp:2026-01-15 reason:soon' >"$work/ignore-soon"
expect "check-trivyignore: an entry that expires in 14 days passes" 0 env TODAY=2026-01-01 "$ti" "$work/ignore-soon"
expect_output "check-trivyignore: an entry that expires in 14 days is warned about" \
  "warning: entry expires on 2026-01-15: CVE-2026-0004" env TODAY=2026-01-01 "$ti" "$work/ignore-soon"
out="$(TODAY=2025-12-31 "$ti" "$work/ignore-soon" 2>&1)"
expect "check-trivyignore: an entry that expires in 15 days is not warned about" 0 test -z "$out"

# ── scan-image.sh ─────────────────────────────────────────────────────────────
si="$(cd "$CHECKS_DIR/../.github/scripts" && pwd)/scan-image.sh"
if command -v jq >/dev/null; then
  stubs="$work/stubs"
  mkdir -p "$stubs"
  cat >"$stubs/trivy" <<'STUB'
#!/usr/bin/env bash
while [ "$#" -gt 0 ]; do
  [ "$1" = "--output" ] && out="$2"
  shift
done
cp "$FAKE_REPORT" "$out"
STUB
  cat >"$stubs/gh" <<'STUB'
#!/usr/bin/env bash
echo "gh $*" >>"$GH_LOG"
for arg in "$@"; do
  [ -n "${prev:-}" ] && [ "$prev" = "--body-file" ] && cat "$arg" >>"$GH_LOG"
  prev="$arg"
done
if [ "$1 $2" = "issue list" ]; then
  echo "$FAKE_OPEN_ISSUE"
fi
STUB
  chmod +x "$stubs/trivy" "$stubs/gh"

  echo '{"Results":[]}' >"$work/report-clean.json"
  cat >"$work/report-found.json" <<'JSON'
{"Results":[{"Vulnerabilities":[
 {"VulnerabilityID":"CVE-2026-1111","PkgName":"libfoo","InstalledVersion":"1.0","FixedVersion":"1.1","Severity":"HIGH"},
 {"VulnerabilityID":"CVE-2026-1111","PkgName":"libfoo","InstalledVersion":"1.0","FixedVersion":"1.1","Severity":"HIGH"}]}]}
JSON

  scan() { # <report> <open-issue> [ignore-file] -> prints the gh log
    : >"$work/gh.log"
    PATH="$stubs:$PATH" GH_LOG="$work/gh.log" FAKE_REPORT="$1" FAKE_OPEN_ISSUE="$2" \
      TODAY=2026-01-01 TRIVY_IGNORE_FILE="${3:-$work/ignore-empty}" "$si" example.invalid/img:latest >/dev/null 2>&1
    cat "$work/gh.log"
  }

  expect_output "scan-image: findings with no open issue create one" "gh issue create" scan "$work/report-found.json" ""
  expect_output "scan-image: findings with an open issue update it" "gh issue edit 7" scan "$work/report-found.json" 7
  expect_output "scan-image: a repeated finding is listed once" "found 1 fixable" scan "$work/report-found.json" ""
  expect_output "scan-image: a clean scan closes the open issue" "gh issue close 7" scan "$work/report-clean.json" 7
  out="$(scan "$work/report-clean.json" "")"
  if grep -qE "issue (create|edit|close)" <<<"$out"; then
    bad "scan-image: a clean scan with no open issue does nothing"
  else
    ok "scan-image: a clean scan with no open issue does nothing"
  fi
  expect_output "scan-image: an expired entry does not stop the report" "CVE-2026-1111" \
    scan "$work/report-found.json" 7 "$work/ignore-expired"
  expect_output "scan-image: the report names the expired entry" "entry expired on 2020-01-01: CVE-2026-0003" \
    scan "$work/report-found.json" 7 "$work/ignore-expired"
  expect_output "scan-image: a clean scan still reports an entry that expires soon" \
    "entry expires on 2026-01-15: CVE-2026-0004" scan "$work/report-clean.json" "" "$work/ignore-soon"
else
  skip "scan-image: issue handling" jq
fi

echo
echo "passed $pass, failed $fail, skipped $skipped"
[ "$fail" -eq 0 ]
