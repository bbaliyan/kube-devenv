#!/usr/bin/env bash
# Behaviour tests for the kube-* verb-scripts in scripts/. Each case runs the real
# script in a temporary workspace, with stub terragrunt, tofu, aws and fzf programs
# first on PATH. The stubs record their arguments in $LOG and print fixed output,
# so no cloud access is needed. Needs bash, git, jq and find.
# No `set -e`: every case runs and failures are counted at the end.
set -uo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

pass=0
fail=0

ok() {
  pass=$((pass + 1))
  echo "ok   $1"
}
bad() {
  fail=$((fail + 1))
  echo "FAIL $1"
}

export LOG="$work/log"
mkdir -p "$work/bin"
cat >"$work/bin/terragrunt" <<'STUB'
#!/usr/bin/env bash
echo "terragrunt $*" >>"$LOG"
if [[ "${1:-}" == output && -f .fail ]]; then
  echo "Error: token expired" >&2
  exit 1
fi
if [[ "${1:-}" == output && "${2:-}" == -json ]]; then
  cat .outputs.json 2>/dev/null || echo '{}'
fi
# find lists the units and stack folders below, and leaves out a unit with an .excluded file, as an exclude block does.
if [[ "${1:-}" == find ]]; then
  [[ -f .nofind ]] && exit 1
  find . \( -name terragrunt.hcl -o -name terragrunt.stack.hcl \) -not -path '*/.terragrunt-cache/*' -printf '%h\n' \
    | while read -r dir; do [[ -f "${dir}/.excluded" ]] || echo "${dir#./}"; done | sort
fi
STUB
for tool in tofu aws; do
  cat >"$work/bin/$tool" <<STUB
#!/usr/bin/env bash
echo "$tool \$*" >>"\$LOG"
STUB
done
cat >"$work/bin/fzf" <<'STUB'
#!/usr/bin/env bash
input="$(cat)"
echo "fzf" >>"$LOG"
if [[ -n "${FZF_PICK:-}" ]]; then grep -m1 -F -- "$FZF_PICK" <<<"$input" || echo "$FZF_PICK"; else head -n1 <<<"$input"; fi
STUB
chmod +x "$work/bin/"*
export PATH="$repo/scripts:$work/bin:$PATH"

# new_ws <name> — an empty workspace with live/ and a git repo, so WORKSPACE_FOLDER and
# the repo root agree. Echoes the path.
new_ws() {
  local ws="$work/$1"
  rm -rf "$ws"
  mkdir -p "$ws/live"
  git -C "$ws" init -q
  echo "$ws"
}

unit() { # <ws> <relative dir> [outputs json]
  mkdir -p "$1/$2"
  : >"$1/$2/terragrunt.hcl"
  [[ -n "${3:-}" ]] && echo "$3" >"$1/$2/.outputs.json"
  return 0
}

# run <ws> <dir below ws> <stdin> <command...> — sets OUT (stdout and stderr) and RC,
# and leaves the stub calls in $LOG.
run() {
  local ws="$1" dir="$2" input="$3"
  shift 3
  : >"$LOG"
  OUT="$(cd "$ws/$dir" && printf '%s\n' "$input" | WORKSPACE_FOLDER="$ws" "$@" 2>&1)"
  RC=$?
}

# check <name> <want rc: 0|nonzero> <pattern in OUT> [pattern in LOG] [pattern LOG must lack]
check() {
  local name="$1" want="$2" out_pat="$3" log_pat="${4:-}" log_absent="${5:-}"
  local good=1
  if [[ "$want" == 0 && $RC -ne 0 ]] || [[ "$want" == nonzero && $RC -eq 0 ]]; then good=0; fi
  [[ -n "$out_pat" ]] && ! grep -qE -- "$out_pat" <<<"$OUT" && good=0
  [[ -n "$log_pat" ]] && ! grep -qE -- "$log_pat" "$LOG" && good=0
  [[ -n "$log_absent" ]] && grep -qE -- "$log_absent" "$LOG" && good=0
  if [[ $good -eq 1 ]]; then
    ok "$name"
  else
    bad "$name (rc=$RC, wanted $want)"
    sed 's/^/     out: /' <<<"$OUT"
    sed 's/^/     log: /' "$LOG"
  fi
}

# ---- kube-tf: the tool follows the files -------------------------------------

ws=$(new_ws tf)
unit "$ws" live/cloud/single
unit "$ws" live/cloud/site/alpha
unit "$ws" live/cloud/site/beta
mkdir -p "$ws/live/cloud/stacky" && : >"$ws/live/cloud/stacky/terragrunt.stack.hcl"
mkdir -p "$ws/live/aws/plain" && : >"$ws/live/aws/plain/main.tf"
mkdir -p "$ws/live/aws/empty"

run "$ws" live/cloud/single "" kube-tf plan
check "kube-tf plan in a unit runs terragrunt plan" 0 "" '^terragrunt plan$'

run "$ws" live/cloud/single "" kube-tf init
check "kube-tf init in a unit bootstraps the backend" 0 "" '^terragrunt init --backend-bootstrap$'

run "$ws" live/cloud/stacky "" kube-tf plan
check "kube-tf plan in a folder with a stack file runs stack run" 0 "" '^terragrunt stack run plan --backend-bootstrap --non-interactive$'

run "$ws" live/cloud/site "" kube-tf plan
check "kube-tf plan in a folder of units runs run --all" 0 "" '^terragrunt run --all -- plan$'

run "$ws" live/aws/plain "" kube-tf plan
check "kube-tf plan in a plain OpenTofu root runs tofu" 0 "" '^tofu plan$' '^terragrunt'

run "$ws" live/aws/empty "" kube-tf plan
check "kube-tf in an empty folder fails with a clear error and runs nothing" nonzero "has no terragrunt.hcl" "" '.'

run "$ws" live/cloud/single "" kube-tf frobnicate
check "kube-tf refuses an unknown verb" nonzero "Usage: kube-tf"

# ---- kube-tf: apply and destroy ask for the path below live/ ---------------

run "$ws" live/cloud/site "wrong" kube-tf apply
check "a wrong confirmation word aborts before any tool runs" nonzero "Confirmation did not match" "" '^terragrunt'

run "$ws" live/cloud/site "cloud/site" kube-tf apply
check "apply over several units lists them with a count, then runs run --all" 0 "ALL 2 units" '^terragrunt run --all --non-interactive --backend-bootstrap -- apply -auto-approve$'
grep -q 'alpha' <<<"$OUT" && grep -q 'beta' <<<"$OUT" && ok "the unit list names each unit" || bad "the unit list names each unit"

run "$ws" live/cloud/stacky "cloud/stacky" kube-tf destroy
check "destroy of a stack file names the folder and shows no count" 0 "ALL units of the stack file" '^terragrunt stack run destroy --backend-bootstrap --non-interactive$'
! grep -qE 'ALL [0-9]+ units' <<<"$OUT" && ok "a stack file shows no unit count" || bad "a stack file shows no unit count"

run "$ws" live/aws/plain "aws/plain" kube-tf apply
check "apply in a plain OpenTofu root runs tofu apply -auto-approve" 0 "" '^tofu apply -auto-approve$'

run "$ws" live/cloud/single "cloud/single" kube-tf apply
check "apply in a unit runs terragrunt apply -auto-approve" 0 "" '^terragrunt apply --backend-bootstrap -auto-approve$'

# ---- select-folder ------------------------------------------------------------

ws=$(new_ws pick)
unit "$ws" live/cloud/site/alpha
unit "$ws" live/cloud/site/beta
unit "$ws" live/cloud/lone
mkdir -p "$ws/live/cloud/stacky/.terragrunt-stack/gen" && : >"$ws/live/cloud/stacky/terragrunt.stack.hcl" && : >"$ws/live/cloud/stacky/.terragrunt-stack/gen/terragrunt.hcl"
mkdir -p "$ws/live/aws/plain" && : >"$ws/live/aws/plain/main.tf"
mkdir -p "$ws/live/cloud/lone/.terragrunt-cache/x" && : >"$ws/live/cloud/lone/.terragrunt-cache/x/terragrunt.hcl"
mkdir -p "$ws/modules/m" && : >"$ws/modules/m/main.tf"

run "$ws" "" "" select-folder --list
check "the picker lists a folder of units and a unit inside it, with no clusters/ folder" 0 "" ""
for want in live/cloud/site live/cloud/site/alpha live/cloud/lone live/cloud/stacky live/aws/plain live/cloud; do
  grep -qx "$want" <<<"$OUT" && ok "the picker lists $want" || bad "the picker lists $want"
done
for absent in terragrunt-stack terragrunt-cache modules; do
  ! grep -q "$absent" <<<"$OUT" && ok "the picker skips $absent" || bad "the picker skips $absent"
done
[[ ! -s "$LOG" ]] && ok "the picker never calls terragrunt" || bad "the picker never calls terragrunt"

run "$ws" "" "" select-folder live/cloud/site
check "select-folder takes a path and prints its label" 0 "Selected: cloud/site" ""
[[ "$(cat "$ws/.vscode/.selected-folder")" == "$ws/live/cloud/site" ]] && ok "the selection is saved to .selected-folder" || bad "the selection is saved to .selected-folder"
grep -q 'cloud/site' "$ws/.vscode/settings.json" && ok "the window title names the folder" || bad "the window title names the folder"

mkdir -p "$ws/live/empty"
run "$ws" "" "" select-folder live/empty
check "select-folder refuses a folder with nothing to apply" nonzero "has no terragrunt.hcl"

run "$ws" "" "" select-folder live/cloud/lone
FZF_PICK="live/aws/plain" run "$ws" "" "" select-folder
check "the interactive picker saves the chosen folder" 0 "Selected: aws/plain"

# ---- kube-run and the saved selection ---------------------------------------

ws=$(new_ws sel)
unit "$ws" live/aws/dev
run "$ws" "" "" kube-run kube-tf plan
check "kube-run without a selection says to run Select Folder" nonzero "Select Folder"

mkdir -p "$ws/.vscode" && echo "$ws/live/gone" >"$ws/.vscode/.selected-folder"
run "$ws" "" "" kube-run kube-tf plan
check "kube-run with a stale selection says to run Select Folder" nonzero "no longer exists"

# ---- kube-cloud-login: the provider is the folder below live/ ------------------

run "$ws" "" "" select-folder live/aws/dev
run "$ws" "" "" kube-cloud-login
check "login in live/aws runs aws sso login" 0 "" '^aws sso login$'

mkdir -p "$work/outside/u" && : >"$work/outside/u/terragrunt.hcl"
mkdir -p "$ws/.vscode" && echo "$work/outside/u" >"$ws/.vscode/.selected-folder"
run "$ws" "" "" kube-cloud-login
check "login outside live/ fails and names the rule" nonzero "not under live/" "" '.'

# ---- verb kinds ------------------------------------------------------------

machine='{"node_provider":{"value":"aws"},"aws_region":{"value":"test-region-1"},"extra_node_refs":{"value":{"dev-vm":{"instance_id":"i-machine","ip":"10.0.0.9","provider":"aws"}}}}'
cluster='{"node_provider":{"value":"aws"},"aws_region":{"value":"test-region-1"},"node_control_ref":{"value":"i-cp"},"cluster_ip":{"value":"10.0.0.1"},"control_plane_node_refs":{"value":{"cp-0":{"instance_id":"i-cp","ip":"10.0.0.1","provider":"aws"}}}}'

ws=$(new_ws kinds)
unit "$ws" live/aws/env/machine "$machine"
unit "$ws" live/aws/env/cluster "$cluster"

select_in() { # <unit dir> — save the selection
  mkdir -p "$ws/.vscode"
  echo "$ws/$1" >"$ws/.vscode/.selected-folder"
}

select_in live/aws/env/machine
run "$ws" "" "" kube-run kube-start
check "Start works on a unit that lists only a standalone machine" 0 "" '^aws ec2 start-instances --instance-ids i-machine '

run "$ws" "" "" kube-run kube-kubeconfig
check "Kubeconfig refuses a unit with no control plane in one line" nonzero "^Error: 'aws/env/machine' is not a cluster: it has no control-plane node\.$" "" '^aws'

run "$ws" "" "" kube-run kube-status
check "Status refuses a unit with no Kubernetes nodes in one line" nonzero "^Error: 'aws/env/machine' is not a cluster: it lists no Kubernetes nodes\.$"

run "$ws" "" "" kube-run kube-secrets
check "Secrets refuses a unit with no control plane" nonzero "is not a cluster"

mkdir -p "$ws/live/aws/plain" && : >"$ws/live/aws/plain/main.tf"
select_in live/aws/plain
run "$ws" "" "" kube-run kube-start
check "a machine verb on a plain OpenTofu folder refuses in one line" nonzero "holds no unit" "" '^aws'

mkdir -p "$ws/live/aws/nothing"
unit "$ws" live/aws/blank '{}'
select_in live/aws/blank
run "$ws" "" "" kube-run kube-start
check "a unit with empty outputs lists no machines" nonzero "lists no machines"

# ---- one unit at a time in a folder of units ------------------------------

machine2='{"node_provider":{"value":"aws"},"aws_region":{"value":"test-region-2"},"extra_node_refs":{"value":{"dev-vm-2":{"instance_id":"i-two","ip":"10.0.1.9","provider":"aws"}}}}'
ws=$(new_ws many)
unit "$ws" live/aws/env/one "$machine"
unit "$ws" live/aws/env/two "$machine2"
select_in() { mkdir -p "$ws/.vscode" && echo "$ws/$1" >"$ws/.vscode/.selected-folder"; }
select_in live/aws/env

FZF_PICK="two" run "$ws" "" "" kube-run kube-start
check "a folder of units gets a unit picker, and the verb acts on the chosen unit" 0 "" '^aws ec2 start-instances --instance-ids i-two '
! grep -q 'i-machine' "$LOG" && ok "the other unit is left alone" || bad "the other unit is left alone"
[[ "$(grep -c 'terragrunt output -json' "$LOG")" -eq 2 ]] && ok "each unit's outputs are read once" || bad "each unit's outputs are read once"

FZF_PICK="all" run "$ws" "" "" kube-run kube-start
check "Start offers all units and starts every machine in them" 0 "" '^aws ec2 start-instances --instance-ids i-machine '
grep -q 'i-two' "$LOG" && ok "all units includes the second unit" || bad "all units includes the second unit"

run "$ws" "" "" kube-run kube-kubeconfig
check "a folder with no cluster in it is refused, with no picker" nonzero "^Error: 'aws/env' is not a cluster" "" '^(aws|fzf)'

# ---- units that cannot be read ---------------------------------------------------

ws=$(new_ws unread)
unit "$ws" live/aws/env/good "$machine"
unit "$ws" live/aws/env/garbled 'not json'
run "$ws" live/aws/env "" kube-shell
check "a unit with unreadable outputs is named, and the others still work" 0 "could not read 1 of 2 units. The first error, from garbled" '^aws ssm start-session --target i-machine '

: >"$ws/live/aws/env/good/.fail"
: >"$ws/live/aws/env/garbled/.fail"
run "$ws" live/aws/env "" kube-shell
check "when no unit can be read it says so, not that there are no machines" nonzero "could not read any unit" "" '^(aws|fzf)'

# ---- units that an exclude block skips are not read ----------------------------

ws=$(new_ws skipped)
unit "$ws" live/aws/env/used "$machine"
unit "$ws" live/aws/env/skipped "$machine2"
: >"$ws/live/aws/env/skipped/.excluded"
: >"$ws/live/aws/env/skipped/.fail"
run "$ws" live/aws/env "" kube-shell
check "a unit that the exclude block skips is neither read nor reported" 0 "" '^aws ssm start-session --target i-machine '
[[ "$(grep -c 'terragrunt output -json' "$LOG")" -eq 1 ]] && ok "with one used unit only the verb reads it" || bad "with one used unit only the verb reads it"
! grep -q 'could not read' <<<"$OUT" && ok "no warning about the skipped unit" || bad "no warning about the skipped unit"

unit "$ws" live/aws/env/second "$machine2"
run "$ws" live/aws/env "" kube-shell
[[ "$(grep -c 'terragrunt output -json' "$LOG")" -eq 2 ]] && ok "with two used units only those two are read" || bad "with two used units only those two are read"

# When every unit is skipped, the error says so, and not that there is no unit yet.
ws2=$(new_ws allskipped)
unit "$ws2" live/aws/env/a "$machine"
unit "$ws2" live/aws/env/b "$machine2"
: >"$ws2/live/aws/env/a/.excluded"
: >"$ws2/live/aws/env/b/.excluded"
run "$ws2" live/aws/env "" kube-shell
check "when every unit is skipped the error says so" nonzero "an exclude block skips every one of them" "" "^aws"

# When find fails, every unit is listed, as before, with a warning.
: >"$ws/live/aws/env/.nofind"
rm -f "$ws/live/aws/env/skipped/.excluded" "$ws/live/aws/env/skipped/.fail"
run "$ws" live/aws/env "" kube-shell
[[ "$(grep -c 'terragrunt output -json' "$LOG")" -eq 3 ]] && ok "when find fails every unit is read" || bad "when find fails every unit is read"
grep -q "terragrunt find. failed" <<<"$OUT" && ok "the fallback says why it is slow" || bad "the fallback says why it is slow"

# ---- the picker offers only what the verb can act on ----------------------------

ws=$(new_ws shell)
unit "$ws" live/aws/23/.terragrunt-stack/eu/.terragrunt-stack/s3-buckets '{}'
unit "$ws" live/aws/23/.terragrunt-stack/eu/.terragrunt-stack/linux-nodes "$machine"
unit "$ws" live/aws/23/.terragrunt-stack/eu/.terragrunt-stack/dev-nodes "$machine2"
: >"$ws/live/aws/23/terragrunt.stack.hcl"
# This fzf also records the lines it was offered.
cp "$work/bin/fzf" "$work/fzf.orig"
printf '#!/usr/bin/env bash\ninput="$(cat)"\necho fzf >>"$LOG"\nsed "s/^/offered: /" <<<"$input" >>"$LOG"\ngrep -m1 -F -- "$FZF_PICK" <<<"$input"\n' >"$work/bin/fzf"
FZF_PICK="dev-vm-2" run "$ws" live/aws/23 "" kube-shell
check "Shell offers nodes and connects to the chosen one" 0 "dev-vm-2" '^aws ssm start-session --target i-two '
grep -qE '^offered: dev-vm.*10\.0\.0\.9.*eu/linux-nodes' "$LOG" && ok "a node line names the node, its address and its unit" || bad "a node line names the node, its address and its unit"
! grep -qE '^offered:.*(s3-buckets|terragrunt-stack)' "$LOG" && ok "units without nodes and generated folder names are not shown" || bad "units without nodes and generated folder names are not shown"
[[ "$(grep -c '^fzf$' "$LOG")" -eq 1 ]] && ok "Shell asks once" || bad "Shell asks once"
cp "$work/fzf.orig" "$work/bin/fzf"

# ---- kube-tasks-merge: sets ---------------------------------------------------

ws=$(new_ws tasks)
export KUBE_DEVENV_TASKS_DIR="$repo/tasks"
run "$ws" "" "" kube-tasks-merge --sets core
labels="$(jq -r '.tasks[].label' "$ws/.vscode/tasks.json")"
check "kube-tasks-merge --sets core succeeds" 0 "" ""
for want in "Select Folder" "Cloud Login" "Init" "Plan" "Apply" "Destroy"; do
  grep -q "$want" <<<"$labels" && ok "core has $want" || bad "core has $want"
done
for absent in "Kubeconfig" "Start Node" "Shell" "Tail"; do
  ! grep -q "$absent" <<<"$labels" && ok "core leaves out $absent" || bad "core leaves out $absent"
done

run "$ws" "" "" kube-tasks-merge
labels="$(jq -r '.tasks[].label' "$ws/.vscode/tasks.json")"
for want in "Select Folder" "Plan" "Start Node" "Shell" "Stop Node" "Kubeconfig" "Secrets" "Tail" "Status"; do
  grep -q "$want" <<<"$labels" && ok "no argument gives $want" || bad "no argument gives $want"
done

run "$ws" "" "" kube-tasks-merge --sets core,machines
labels="$(jq -r '.tasks[].label' "$ws/.vscode/tasks.json")"
grep -q "Shell" <<<"$labels" && ! grep -q "Kubeconfig" <<<"$labels" && ok "core,machines has the machine buttons and no cluster buttons" || bad "core,machines has the machine buttons and no cluster buttons"

run "$ws" "" "" kube-tasks-merge --sets core,bogus
check "an unknown set is refused" nonzero "unknown set 'bogus'"

grep -q 'select-folder' "$repo/tasks/core.json" && ! grep -rq 'select-cluster\|kube-init\|kube-apply' "$repo/tasks" && ok "the task files use the new names" || bad "the task files use the new names"

# ---- failures must not destroy what was there ----------------------------------

ws=$(new_ws keep)
unit "$ws" live/aws/cl "$cluster"
mkdir -p "$ws/home/.kube" && echo "old kubeconfig" >"$ws/home/.kube/cl-test-region-1.yaml"
HOME="$ws/home" run "$ws" live/aws/cl "" kube-kubeconfig
check "Kubeconfig fails when the node returns none" nonzero "did not return a kubeconfig" "aws ssm wait command-executed"
[[ "$(cat "$ws/home/.kube/cl-test-region-1.yaml")" == "old kubeconfig" ]] && ok "the old kubeconfig is kept" || bad "the old kubeconfig is kept"

unit "$ws" live/aws/eks '{"node_provider":{"value":"eks"},"aws_region":{"value":"test-region-1"},"cluster_name":{"value":"managed"}}'
mkdir -p "$ws/home/.kube" && : >"$ws/home/.kube/managed-test-region-1.yaml"
HOME="$ws/home" run "$ws" live/aws/eks "" kube-kubeconfig
check "Kubeconfig works on an EKS cluster, which has no control-plane node" 0 "Written to" '^aws eks update-kubeconfig --name managed '

pve_cluster='{"node_provider":{"value":"proxmox"},"cluster_name":{"value":"pve"},"node_control_ref":{"value":"101"},"cluster_ip":{"value":"192.0.2.10"},"control_plane_node_refs":{"value":{"cp-0":{"instance_id":"101","ip":"192.0.2.10","provider":"proxmox"}}}}'
unit "$ws" live/proxmox/cl "$pve_cluster"
printf '#!/usr/bin/env bash\necho "ssh $*" >>"$LOG"\necho "apiVersion: v1"\n' >"$work/bin/ssh"
chmod +x "$work/bin/ssh"
HOME="$ws/home" PROXMOX_VM_SSH_KEY=key run "$ws" live/proxmox/cl "" kube-kubeconfig
check "Kubeconfig reads the file as root on Proxmox" 0 "Written to" 'sudo -n cat /etc/rancher/rke2/rke2.yaml$'

got="$(printf 'Enable succeeded:\n[stdout]\napiVersion: v1\n\n[stderr]\nnoise\n' | bash -c 'source "$1"; azure_stdout' _ "$repo/scripts/kube-common.sh")"
[[ "$got" == "apiVersion: v1" ]] && ok "the Azure wrapper is removed" || bad "the Azure wrapper is removed"

mkdir -p "$ws/.vscode" "$ws/.devcontainer"
echo "old tasks" >"$ws/.vscode/tasks.json"
echo "{ broken" >"$ws/.devcontainer/tasks-custom.json"
run "$ws" "" "" kube-tasks-merge
check "a broken custom task file fails the merge" nonzero ""
[[ "$(cat "$ws/.vscode/tasks.json")" == "old tasks" ]] && ok "the old tasks.json is kept" || bad "the old tasks.json is kept"

mkdir -p "$ws/modules/m" && : >"$ws/modules/m/main.tf"
run "$ws" "" "" select-folder modules/m
check "select-folder refuses a folder outside live/" nonzero "is not under"

# ---- all units: no stdin for ssh, and units without machines are left out -------

ws=$(new_ws all)
pve() { printf '{"node_provider":{"value":"proxmox"},"extra_node_refs":{"value":{"%s":{"instance_id":"%s","provider":"proxmox"}}}}' "$1" "$2"; }
unit "$ws" live/proxmox/site/a "$(pve a 101)"
unit "$ws" live/proxmox/site/b '{}'
unit "$ws" live/proxmox/site/c "$(pve c 103)"
# Like the real ssh, this one reads stdin.
printf '#!/usr/bin/env bash\ncat >/dev/null\necho "ssh $*" >>"$LOG"\n' >"$work/bin/ssh"
chmod +x "$work/bin/ssh"
FZF_PICK="all" PROXMOX_VE_ENDPOINT="https://pve.test:8006" run "$ws" live/proxmox/site "" kube-stop
check "Stop all leaves out a unit with no machines and succeeds" 0 "== a" "qm shutdown 101"
! grep -q '== b' <<<"$OUT" && ok "the unit with no machines is not visited" || bad "the unit with no machines is not visited"
grep -q 'qm shutdown 103' "$LOG" && ok "a unit after an ssh call still runs" || bad "a unit after an ssh call still runs"

# The status probe on a node image that bakes both RKE2 units. A fake systemctl
# answers from $ACTIVE (running unit) and $UNITS (unit files that exist).
probe_bin="$work/probe-bin"
mkdir -p "$probe_bin"
cat >"$probe_bin/systemctl" <<'STUB'
#!/usr/bin/env bash
case "$1" in
  is-active) [[ " $ACTIVE " == *" ${@: -1} "* ]] ;;
  is-failed) [[ " ${FAILED:-} " == *" ${@: -1} "* ]] ;;
  list-unit-files) for u in $UNITS; do echo "$u.service enabled"; done ;;
esac
STUB
# Only root can read the kubeconfig, so this kubectl answers only through sudo.
cat >"$probe_bin/kubectl" <<'STUB'
#!/usr/bin/env bash
[[ "${AS_ROOT:-}" == 1 ]] && echo "node Ready control-plane 1m v1"
STUB
cat >"$probe_bin/sudo" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == -n ]] && shift
AS_ROOT=1 exec "$@"
STUB
chmod +x "$probe_bin/systemctl" "$probe_bin/kubectl" "$probe_bin/sudo"
probe_script="$(bash -c 'source "$1/scripts/kube-common.sh"; rke2_status_probe_script' _ "$repo")"
probe() { # expected, ACTIVE, UNITS, FAILED
  local got
  got="$(ACTIVE="$2" UNITS="$3" FAILED="${4:-}" PATH="$probe_bin:$PATH" bash -c "$probe_script")"
  [[ "$got" == "$1" ]] && ok "status probe: $1 ($2|$3|${4:-})" || bad "status probe: wanted $1, got $got ($2|$3|${4:-})"
}
probe complete "rke2-agent" "rke2-server rke2-agent"
probe complete "rke2-server" "rke2-server rke2-agent"
probe in-progress "" "rke2-server rke2-agent"
probe not-started "" ""
probe failed "" "rke2-server rke2-agent" "rke2-agent"

echo
echo "verbs: ${pass} passed, ${fail} failed"
[[ "$fail" -eq 0 ]]
