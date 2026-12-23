# kube-devenv verb-scripts

The kube-devenv image installs these commands to `/usr/local/bin/`. Each VS Code task
([README](../README.md#vs-code-tasks)) calls one of them. You can also run them in a
terminal, in a script or in a pipeline.

## The selected folder

The verbs act on **the selected folder**: any folder under `live/`. The kind of folder
comes from the files in it:

| Files in the folder | Kind | `kube-tf` runs |
|---|---|---|
| `terragrunt.hcl` | unit | `terragrunt <verb>` |
| `terragrunt.stack.hcl` | stack file | `terragrunt stack run <verb>` |
| units in folders below, and no `terragrunt.hcl` | folder of units | `terragrunt run --all -- <verb>` |
| only `*.tf` files | plain OpenTofu root | `tofu <verb>` |
| anything else | nothing to apply | an error, and nothing runs |

The words "unit" and "stack" mean what they mean in Terragrunt. A stack run writes a
`.terragrunt-stack/` folder into the folder. Add it to `.gitignore`.

`select-folder` saves the choice in `.vscode/.selected-folder`. `kube-run <verb>` goes to
the selected folder and runs the verb there. From a terminal you can also `cd` to the
folder and run the verb yourself.

## The verbs

| Script | Purpose |
|---|---|
| `select-folder` | Pick and save the selected folder. It lists every folder under `live/` that has a unit, a stack file or a `.tf` file, and every folder that holds units. It reads files only. You can type a path, which must be under `live/`. `--list` prints the choices, `--current` prints the saved folder. |
| `kube-run` | Go to the selected folder and run a `kube-*` verb. Every VS Code task calls it. |
| `kube-cloud-login` | Log in to the provider: `aws sso login`, `az login` or the Proxmox token refresh. The provider is the folder right below `live/` (`live/<provider>/...`), so this works before the first init. A folder outside `live/` is an error. |
| `kube-tf` | `init`, `plan`, `apply` or `destroy` on the folder, with the tool that fits it (table above). `apply` and `destroy` print what they will touch, list the units of a folder of units with their count, and ask you to type the folder's path below `live/`. A stack file shows no count, because Terragrunt generates its units later. In a stack folder, `init`, `plan` and `apply` stop if a generated unit folder is no longer in the stack file (see "Stale stack units"). `apply` and `destroy` are refused on a folder of units that holds stack folders: select one stack folder. |
| `kube-start` | Start stopped machines. Works on any unit that lists machines. |
| `kube-stop` | Stop machines. Stopping all nodes of an AWS cluster also scales its autoscaled groups to zero. Start does not scale them up again: the group's schedule, its autoscaler or you must. |
| `kube-shell` | Break-glass shell on a machine (SSM session, Azure run-command or SSH for Proxmox). |
| `kube-status` | Report the RKE2 join status of a node: `not-started`, `in-progress`, `failed` or `complete`. It asks the node itself, so no status file is involved. |
| `kube-tail` | Live-tail a node's bootstrap log. Apply returns before the node joins, so this is how to watch it. |
| `kube-kubeconfig` | Write the kubeconfig to `~/.kube/<cluster>.yaml`, or `~/.kube/<cluster>-<region>.yaml` where the provider has a region. `<cluster>` is the module's `cluster_name` output. |
| `kube-secrets` | Print in-cluster secrets, such as the Argo CD admin password. Run it after `kube-kubeconfig`. |
| `kube-proxmox-login` | Refresh the 8-hour Proxmox API token over SSH. `kube-cloud-login` calls it. |
| `kube-tasks-merge` | Write `.vscode/tasks.json` from the named task sets and the repo's `tasks-custom.json`. See "Task sets". |

## Which unit a verb acts on

Start, Stop, Shell, Tail, Status, Kubeconfig and Secrets act on **one unit**.

- If the selected folder is a unit, the verb acts on it.
- If the folder holds several units, or is a stack file, the verb reads the outputs of the units
  that the folder uses, a few at a time, and offers only what it can act on. A unit that an
  `exclude` block skips is not read. Shell, Tail and Status list
  the nodes (name, address and unit). The others list the units that qualify. With one
  choice there is no prompt. A unit that cannot be read is reported.
- Start and Stop also offer **all**. They then act on every unit that has machines, one
  after the other. A unit that fails is reported, and the others still run.
- The choice is not saved. To act often on one unit, select that folder with `select-folder`.
- A stack file has units only after Terragrunt generated them. Run `kube-tf init` first.

After you choose a unit, the verb reads that unit's outputs once. If the unit is the wrong
kind, it stops with one line and does nothing else:

| Verb | The unit must | The refusal says |
|---|---|---|
| Start, Stop, Shell | list machines (`control_plane_node_refs`, `worker_node_refs`, `node_pools`, `static_nodes` or `extra_node_refs`) | `lists no machines` |
| Tail, Status | list Kubernetes nodes (the same, without `extra_node_refs`) | `is not a cluster: it lists no Kubernetes nodes` |
| Kubeconfig, Secrets | name a control-plane node (`node_control_ref`), or be an EKS cluster | `is not a cluster: it has no control-plane node` |

A standalone machine that sits next to a cluster, in an `extra_node_refs` output
of the form `{ "<name>" = { instance_id = "...", ip = "...", provider = "aws" } }`, is a
machine and not a cluster. Start, Stop and Shell accept it. Tail and Status leave it out,
because they read RKE2 on the node.

Tail and Status accept a worker unit, because they read RKE2 on any Kubernetes node.
Kubeconfig and Secrets need the control-plane unit. Autoscaled nodes (AWS Auto Scaling
groups, Azure VMSS) are not listed: Terraform has no per-instance list for them.

## Task sets

The image ships three task sets, one file each in `/usr/share/kube-devenv/tasks/`:

| Set | Tasks |
|---|---|
| `core` | Select Folder, Cloud Login, Init, Plan, Apply, Destroy |
| `machines` | Start Node, Stop Node, Shell |
| `cluster` | Tail, Status, Kubeconfig, Secrets |

`kube-tasks-merge --sets core,machines` merges only the named sets. With no `--sets` it
merges all three. A repo names its sets in the `postStartCommand` of its
`devcontainer.json`. A pipeline has no buttons and calls `kube-tf` directly.

A task in `tasks-custom.json` can carry a `providers` array. `kube-tasks-merge` drops it
unless the repo has a matching `live/<provider>/` folder, and removes the key from the
output. A repo with no `live/`, or an empty one, keeps everything.

## Provider dispatch

`kube-tf` never branches on the provider. Terragrunt reads the provider module from the
unit's own `terragrunt.hcl`.

The other verbs call provider APIs, so they read `node_provider` from the unit's outputs
(`terragrunt output -json`) and branch on it. `kube-cloud-login` is the exception: it must
work before any state exists, so it reads the provider from the `live/<provider>/` folder.

## Picking a node

A unit can hold several nodes. Shell, Tail, Status, Start and Stop read the node refs of
the unit and ask with `fzf` when there is more than one. Start and Stop also offer "all".
With one node there is no prompt.

`kube-kubeconfig` reads from the control-plane node. Once a node has joined, which node you
read from does not change the result, because the server address is rewritten to the
cluster's shared name or IP.

On Proxmox, Kubeconfig and Status log in over SSH and read a file that only root can read.
The SSH user must be able to run `sudo` without a password. The default user of a cloud
image can.

## Stale stack units

Terragrunt regenerates the units that a stack file defines. It never deletes the folder of
a unit that you removed from the file or moved. A stack run then runs that old folder too.
That can create a second copy of a resource next to the first.

In a stack folder, `kube-tf init`, `plan` and `apply` compare first. They generate the
stack in a scratch copy of the repository and compare its generated unit folders with the ones on disk.
This covers nested stacks and units made with `no_dot_terragrunt_stack`. A unit that you
committed is not generated and is never listed. If a generated folder on disk is extra,
the command stops with exit code 1 and lists each extra folder. It deletes nothing. A unit
that is defined but not yet generated is not a problem.

If `kube-tf` stops, do these steps:

1. In each listed folder, run `terragrunt state list`.
2. If it fails, do not run the clean. Fix the error first (see below).
3. If a folder lists resources, run `terragrunt destroy` in that folder.
4. When every folder lists no resources, run `terragrunt stack clean` in the stack folder.

Details:

- A clean deletes every generated folder at once. A deleted folder can no longer reach its
  state, so its resources would stay in the cloud.
- Run `terragrunt stack clean` in the stack folder. It does nothing inside a unit folder.
- Treat a list as empty only when `state list` succeeds and prints nothing.
- `kube-tf` never cleans for you.
- If one listed folder depends on another, destroy the dependent folder first. A destroy
  that gets stuck leaks nothing as long as you do not run the clean.

If `state list` fails, a common cause is a dependency unit with no outputs. That unit was
destroyed or never applied. In the dependent unit, `terragrunt init` and `terragrunt destroy`
fail the same way. Use one of these ways out:

1. If the dependency unit still has its resources, run `kube-tf destroy` in the stack
   folder. It destroys the dependent units before the units they depend on. If the
   dependency unit is already destroyed, this fails the same way.
2. If the dependency unit is already destroyed, read the state without Terragrunt. For the local backend, run
   `tofu state list -state=<path to the unit's terraform.tfstate>` from any folder. For
   another backend, use the tool of that backend.

`kube-tf destroy` does not stop. It must reach every unit on disk. It prints one line that
names the extra folders and says it will destroy them too.

Known limits:

- The scratch copy is made in the temporary folder and removed when the script ends. It
  keeps the folder names from the repository root down. A stack file that reaches outside
  the repository cannot be checked.
- Terragrunt fetches a remote source twice, once for the copy and once for the run.
