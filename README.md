# kube-devenv

[![Build and publish image](https://github.com/bbaliyan/kube-devenv/actions/workflows/build.yml/badge.svg)](https://github.com/bbaliyan/kube-devenv/actions/workflows/build.yml)
[![Latest release](https://img.shields.io/github/v/release/bbaliyan/kube-devenv)](https://github.com/bbaliyan/kube-devenv/releases/latest)
[![License: Apache-2.0](https://img.shields.io/github/license/bbaliyan/kube-devenv)](LICENSE)

Pre-built, multi-arch (`linux/amd64` + `linux/arm64`) container image providing a
consistent, pinned toolchain for consuming and operating the kube-\* platform. Used
by developers in VS Code devcontainers, by CI pipelines (dev/CI parity — same image
everywhere), and by operators managing clusters provisioned with
[kube-compute](https://github.com/bbaliyan/kube-compute).

## Quick start: VS Code devcontainer

Create `.devcontainer/devcontainer.json` in your repo with the following content.
The image is pinned with both a tag and a digest (`tag@sha256:...`). The tag is
human-readable; the digest makes the reference **immutable** — even if the tag is
repointed, Docker pulls exactly the layers that were built and signed. This protects
against supply chain attacks where a compromised registry rewrites a tag.
[Renovate](https://docs.renovatebot.com) keeps the digest current automatically via PR.

```jsonc
{
  // renovate: datasource=docker depName=ghcr.io/bbaliyan/kube-devenv
  "image": "ghcr.io/bbaliyan/kube-devenv:latest@sha256:295cb6d26fedbc7487d0265b86c6109638282e51c45d3d4649cf5dda99d65a0c",
  "name": "my-project",
  "initializeCommand": "mkdir -p ~/.aws ~/.kube ~/.config/age ~/.kube-compute",
  "postStartCommand": "kube-tasks-merge --sets core,machines,cluster",
  "postCreateCommand": {
    "pre-commit": "pre-commit install || true",
    "proxmox-env": "printf '%s\\n' 'test -f /root/.kube-compute/proxmox && source /root/.kube-compute/proxmox' 'test -f /root/.kube-compute/proxmox-endpoint && source /root/.kube-compute/proxmox-endpoint' > /etc/kube-compute-env.sh && grep -q 'kube-compute-env.sh' ~/.bashrc || echo 'source /etc/kube-compute-env.sh' >> ~/.bashrc"
  },
  "mounts": [
    "source=${localEnv:HOME}/.aws,target=/root/.aws,type=bind,readonly",
    "source=${localEnv:HOME}/.kube,target=/root/.kube,type=bind",
    "source=${localEnv:HOME}/.config/age,target=/root/.config/age,type=bind,readonly",
    "source=${localEnv:HOME}/.kube-compute,target=/root/.kube-compute,type=bind",
    "source=/run/host-services/ssh-auth.sock,target=/ssh-agent,type=bind"
  ],
  "remoteEnv": {
    "SSH_AUTH_SOCK": "/ssh-agent",
    "BASH_ENV": "/etc/kube-compute-env.sh"
  },
  "remoteUser": "root"
}
```

Add mounts/env for whichever providers you actually use (AWS: `~/.aws`,
`AWS_PROFILE`; Azure: `~/.azure`, `ARM_SUBSCRIPTION_ID`/`ARM_TENANT_ID`) — see
[`examples/vscode/devcontainer.json`](https://github.com/bbaliyan/kube-devenv/blob/main/examples/vscode/devcontainer.json)
for a fuller example covering all three providers at once, plus VS Code extension
recommendations.

Proxmox setup (one-time, on your host — not in the container):

```bash
mkdir -p ~/.kube-compute
echo "export PROXMOX_VE_ENDPOINT='https://pve.local:8006'" > ~/.kube-compute/proxmox-endpoint
```

`~/.kube-compute` is mounted and auto-sourced in every terminal — and in VS Code Tasks,
which run as `bash -c '...'` and don't source `~/.bashrc` at all, hence the `BASH_ENV`
above — so this survives container rebuilds and works regardless of whether VS Code was
launched from a terminal or from Finder/Spotlight/Dock, unlike forwarding
`PROXMOX_VE_ENDPOINT` via `remoteEnv`/`${localEnv:...}`, which silently does nothing in
the GUI-launch case. Then click **Cloud Login** at the start of each session to fetch or
refresh the Proxmox API token (expires after 8h) — see [VS Code Tasks](#vs-code-tasks)
below.

Reopen your repo in VS Code → **Reopen in Container**. Renovate keeps the digest
current via automated PRs once configured.

## VS Code Tasks

Once the container is running, you work by clicking a task instead of typing commands.
Open the Command Palette and choose **Tasks: Run Task**, or use the status bar if you
have the
[Task Explorer / Tasks button](https://marketplace.visualstudio.com/items?itemName=actboy168.tasks)
extension. `kube-tasks-merge` writes the tasks to `.vscode/tasks.json` on container start.

The tasks come in three sets. Your repo names the sets it wants in the
`postStartCommand` of its `devcontainer.json`:

```jsonc
"postStartCommand": "kube-tasks-merge --sets core,machines,cluster"
```

With no `--sets`, you get all three. A repo that manages only machines names
`--sets core,machines`.

Typical order of use, top to bottom:

| Set | Task | Purpose |
|---|---|---|
| core | **Select Folder** | Pick the folder under `live/` that the other tasks act on. Run this first. The folder can be one unit, a folder of units, a folder with a `terragrunt.stack.hcl`, or a plain OpenTofu root. |
| core | **Cloud Login** | Log in to the folder's provider (AWS SSO, Azure CLI or the Proxmox token refresh). The provider is the folder right below `live/`, so this works before the first Init. |
| core | **Init**, **Plan**, **Apply**, **Destroy** | Run the tool that fits the folder, through `kube-tf`. Apply and Destroy ask you to type the folder's path below `live/`. In a stack folder, Init, Plan and Apply stop if a generated unit folder is no longer in the stack file. See [scripts/README.md](scripts/README.md#stale-stack-units). |
| machines | **Start Node**, **Stop Node** | Start or stop one machine of a unit, or all of them. In a folder of units you pick a unit, or all units. |
| machines | **Shell** | Break-glass shell on a machine, with no inbound port. |
| cluster | **Tail** | Live-tail a node's bootstrap log. Apply returns before a node finishes joining, so this is how to watch it. |
| cluster | **Status** | Report the RKE2 join status of a node. |
| cluster | **Kubeconfig** | Write the cluster's kubeconfig to `~/.kube/<cluster>.yaml` (`-<region>` is added where the provider has a region, so same-named clusters in different regions do not collide). `<cluster>` is the name the cluster module reports. |
| cluster | **Secrets** | Print in-cluster secrets, for example the Argo CD admin password. Run it after Kubeconfig. |

A task that needs a machine or a cluster reads one unit's outputs. If the unit is the wrong
kind, the task stops with one line, for example `'aws/env/machine' is not a cluster: it has no
control-plane node.`

Prefer the terminal, or need this outside VS Code (CI, scripting)? Every task is a thin
wrapper around a plain CLI command. In a pipeline, call `kube-tf` directly. See
[`scripts/README.md`](scripts/README.md) for the full reference.

## What's inside

| Tool | Purpose |
|---|---|
| `tofu` | OpenTofu — IaC provisioning |
| `terragrunt` | Terragrunt — DRY wrapper + state management |
| `kubectl` | Kubernetes CLI (minor tracks `k8s_version` in kube-compute) |
| `kubectl ate` | Agent Substrate CLI, at the release that the clusters run (see [kubectl ate](#kubectl-ate)) |
| `helm` | Helm package manager |
| `aws` | AWS CLI v2 |
| `sops` + `age` | Secret encryption (SOPS + age backend) |
| `gh` | GitHub CLI |
| `packer` `xorriso` `ansible-playbook` `nsupdate` | Image bake (xorriso builds the discs of Packer's `cd_files` and `cd_content`), node configuration, dynamic DNS updates |
| `gitleaks` | Secret scanning (pre-commit + CI) |
| `trivy` | IaC misconfiguration + image vulnerability scanning |
| `yamlfmt` `shfmt` | Formatting linters |
| `ruff` `ty` `uv` `actionlint` | Python lint, format and type checks, Python environments, and GitHub Actions workflow checks |
| `bats` | Run Bash test suites with Bats Core |
| `shellcheck` `hadolint` `yamllint` | Shell, Dockerfile and YAML linters |
| `tflint` | Terraform linter, with the AWS ruleset baked in (see [tflint](#tflint-and-terraform-docs)) |
| `terraform-docs` | Writes and checks the input and output tables in a module README |
| `kubeconform` `promtool` | Kubernetes manifest schema check, Prometheus rule check |
| `ct` `helm unittest` | Helm chart lint and unit tests |
| `pre-commit` `python3` `pyyaml` | Pre-commit framework + YAML parsing |
| `kube-*` verb-scripts | Provider-agnostic cluster operations — see [scripts/README.md](scripts/README.md) |

### kubectl ate

`kubectl ate` manages the actors and workers of
[Agent Substrate](https://github.com/agent-substrate/substrate). Its release must match
the Agent Substrate release of the cluster.

By default, it port-forwards to the API server of the cluster in your kubeconfig, and
signs in with a Kubernetes ServiceAccount token. To pass another bearer token, use
`--token-file`. To use the preview features that the server enables, add `--preview`.
For all flags, run `kubectl ate --help`.

### tflint and terraform-docs

The AWS ruleset of tflint is part of the image. It lives in `/usr/share/tflint/plugins`
(`TFLINT_PLUGIN_DIR`), so any user can read it and `tflint --init` is not needed.

To use it, add a `.tflint.hcl` to the repo:

```hcl
plugin "aws" {
  enabled = true
}
```

Then run `tflint --chdir <module>`. Do not set `source` or `version` in the block.
If you do, tflint expects an installed plugin and asks for `tflint --init`, which
downloads from GitHub.

To keep the input and output tables of a module README current, put the markers
`<!-- BEGIN_TF_DOCS -->` and `<!-- END_TF_DOCS -->` in the README. Then run:

```bash
terraform-docs markdown table --output-file README.md --output-mode inject <module>
```

To fail when a table is stale, add `--output-check`.

All versions are pinned in the `Dockerfile` via Renovate-managed `ARG` annotations and
update automatically via PR.

### Shared check scripts

The image carries the scripts that a repo's `make test-commit` calls, at a fixed path:
`/usr/share/kube-devenv/checks/`. A repo's Makefile wires them to its own paths. A fix
reaches every repo when it bumps the image pin.

| Script | What it does |
|---|---|
| `argocd-removal.sh <rendered file or dir>...` | Fails when an Argo CD `Application` or `AppProject` lacks `resources-finalizer.argocd.argoproj.io`. An `Application` can also use its `/foreground` or `/background` form. An `AppProject` cannot, because Argo CD never removes these forms from a project. To keep its resources, an object has no form of the finalizer, sets the annotation `kube-stack/keep-resources-on-delete: <reason>` and sets `argocd.argoproj.io/sync-options: Prune=false,Delete=false`. A finalizer together with this opt-out fails. Pass rendered manifests, not Helm templates; `-` reads standard input. No argument may be empty, and together they must hold at least one of the two kinds. It does not check the template inside an `ApplicationSet`. The rule is the JSON Schema in `argocd-removal/`. |
| `secrets.sh [dir] [base-ref]` | Runs gitleaks with the default rules plus `gitleaks.toml`: AWS account IDs and internal URL shapes. With a base ref (a pull request), it scans only `<base-ref>..HEAD`, so a bad commit on another branch cannot fail the check. Without one, it scans the full history of HEAD, never all refs. `make secrets BASE_REF=origin/main` passes the base ref. A repo with its own `.gitleaks.toml` should `[extend]` the shared file to add its allowlist. |
| `commit-messages.sh <base-ref>` | Fails on a missing `Signed-off-by` (set `REQUIRE_SIGNOFF=0` to turn that off) and on `Co-Authored-By` or `Generated with` lines. A `Co-authored-by` line for a GitHub App (`name[bot] <id+name[bot]@users.noreply.github.com>`), which GitHub adds on a squash merge of a Renovate PR, passes. Skips when there is no base commit. |
| `helm-kubeconform.sh [dir]` | Runs `helm lint` and `helm template` for every chart, then validates all the output in one run of kubeconform with a CRD schema catalog, so it downloads each schema once. A chart is rendered with its defaults and with each `<chart>/ci/*values.yaml`. Set `HELM_VALUES_ROOT=tests/values` to read the test values from `tests/values/<chart>/*.yaml` instead: a chart with such files is checked with each file and not with its defaults. Set `MANIFEST_DIRS` to check plain manifest folders too. |
| `python.sh <file>...` | Runs `ruff check` and `ruff format --check` on the named files, with the repo's own Ruff settings. It does not run ty, which needs each project's own environment. |
| `shell.sh <file>...` | Runs `shellcheck -S warning` and `shfmt -d` on the named files. Both tools read the dialect from the shebang or extension. shfmt takes its style from `.editorconfig` and defaults to tabs without one. |
| `workflows.sh <file>...` | Runs actionlint on the named GitHub Actions workflows. actionlint also runs ShellCheck on their `run:` scripts. |
| `pipeline-lint.sh [dir]` | Fails when a GitHub workflow or GitLab file runs a check itself. Pipeline files may only call `make`. List exceptions in `.pipelinelintignore`. |
| `smoke.sh` | Runs the version command of every tool in `tools.txt`. The image build runs it, so a missing tool fails the build. |

A repo's own `.gitleaks.toml` extends the shared file and adds its allowlist:

```toml
[extend]
path = "/usr/share/kube-devenv/checks/gitleaks.toml"

[[allowlists]]
paths = ['''docs/example\.md''']
```

`make test-commit` runs the repo's own lint. `make test-integration` builds the image and
runs `tests/checks.sh` inside it.

## Supply chain: what's in a given image, and is it safe

Every tagged release (`ghcr.io/bbaliyan/kube-devenv:vX.Y.Z`) gets:

- **A signed build provenance attestation and an SBOM**, published via GitHub's
  native [Artifact Attestations](https://docs.github.com/en/actions/security-guides/using-artifact-attestations-to-establish-provenance-for-builds)
  (not raw cosign or Docker Buildx's own `provenance`/`sbom` flags — GHCR doesn't
  implement the OCI Referrers API those rely on, so anything attached that way has
  nowhere to surface and is only reachable via raw digest lookups in build logs).
  These show up on this repo's
  [Attestations page](https://github.com/bbaliyan/kube-devenv/attestations) and
  verify with:
  ```bash
  gh attestation verify oci://ghcr.io/bbaliyan/kube-devenv:vX.Y.Z --owner bbaliyan
  ```
  which confirms both what's in the image (the SBOM) and that it was actually built
  by this repo's own `build.yml`, from a specific commit — not just "signed by
  someone with push access."
- **A [Trivy](https://github.com/aquasecurity/trivy) scan** for CRITICAL/HIGH
  vulnerabilities on every release build; results are uploaded to this repo's
  [Security tab](https://github.com/bbaliyan/kube-devenv/security/code-scanning).
  The scan doesn't block a release — check the Security tab before deploying if that
  matters for your use case.
- **A weekly scan of the published image.** `.github/workflows/scan.yml` scans
  `:latest` every Monday. Findings open one issue labelled `image-vulnerabilities`.
  Later scans update that issue, and a clean scan closes it. To accept a finding for
  a while, add it to `.trivyignore` with an `exp:YYYY-MM-DD` date. `make test-commit`
  fails when an entry has no date or the date has passed. It warns 14 days before
  the date, and the weekly scan puts that warning in the issue.
- **A check against consumers.** Each run on `main` or a tag runs
  `make test-commit` of `kube-compute` and `kube-platform` in the new image. A red
  `consumers` job does not block the release.
- **A scan before the push.** The build scans both architectures and publishes
  nothing on a CRITICAL finding that has a fix and is not in `.trivyignore`. Pull
  requests run the same scan.
- **A dependency version matrix**, in two places: the tool versions Renovate pins via
  Dockerfile `ARG`s (`tofu`, `terragrunt`, `kubectl`, `kubectl-ate`, `helm`, `sops`, `age`,
  `gitleaks`, `trivy`, `tflint`, its AWS ruleset, `terraform-docs`, `yamlfmt`, `shfmt`, `ruff`, `ty`, `uv`,
  `actionlint`, `fzf`, `aws-cli`, `session-manager-plugin`, `ansible-core`,
  `ansible-lint`, `boto3`, and the `amazon.aws`, `ansible.windows` and `ansible.posix`
  collections) are baked in as OCI labels (`io.kube-devenv.version.*`) — read them offline with
  `docker inspect ghcr.io/bbaliyan/kube-devenv:vX.Y.Z` or
  `crane config ghcr.io/bbaliyan/kube-devenv:vX.Y.Z`, no registry UI needed. The
  [GitHub Release](https://github.com/bbaliyan/kube-devenv/releases)' notes hold the
  versions that the released image itself reports.
- **Pinned build inputs.** The base image and `kubectl` are pinned by image digest.
  `tofu`, `terragrunt`, `sops`, `helm-unittest`, `kubectl-ate`, `ruff`, `ty`, `uv`
  and `actionlint` are pinned by SHA256. The build verifies the signature of `helm`.
  The other tools are pinned by the version in their download URL. The image carries `ansible-core`, `ansible-lint`,
  `boto3` (with its matching `botocore`) and the `amazon.aws`, `ansible.windows` and
  `ansible.posix` collections, so a playbook that reaches AWS nodes over Session Manager runs
  with no install step, and the `ansible.posix.profile_tasks` and `ansible.posix.timer`
  callbacks can time each step of a run. The collections are in
  `/usr/share/ansible/collections`, on Ansible's default collections path: a repo that sets `collections_path` or `ANSIBLE_COLLECTIONS_PATH`
  replaces that default and must leave it unset or list the directory. Any other
  collection or Python dependency is still playbook-specific and installed by the playbook's
  own repo, as kube-compute's `node-bootstrap` module does for its own.

See [`.github/workflows/build.yml`](.github/workflows/build.yml) for the exact steps.

## Other ways to use this image

### CI pipeline

Reference the image directly in your GitHub Actions workflow:

```yaml
jobs:
  validate:
    runs-on: ubuntu-latest
    container:
      # renovate: datasource=docker depName=ghcr.io/bbaliyan/kube-devenv
      image: ghcr.io/bbaliyan/kube-devenv:latest@sha256:295cb6d26fedbc7487d0265b86c6109638282e51c45d3d4649cf5dda99d65a0c
    steps:
      - uses: actions/checkout@v4
      - run: tofu fmt -check && tofu validate
```

### Build locally (contributors / kube-devenv development only)

```bash
# Apple Silicon (M1/M2/M3/M4 — arm64)
docker buildx build --platform linux/arm64 --load -t kube-devenv:local .

# Intel / AMD Mac or Linux (amd64)
docker buildx build --platform linux/amd64 --load -t kube-devenv:local .
```

> CI builds both architectures on every `v*` tag and on every change to `main` that touches the image files, via `.github/workflows/build.yml`.
> A `main` build gets two tags: `edge`, which always points to the newest `main` build, and `sha-<commit>`. Use `edge` to try a change before the release. Pin the digest too, as for any tag.
> The `docker buildx create --name multi --driver docker-container --use` builder is only
> needed if you want to build and push multi-arch locally.

### Verify tool versions

```bash
docker run --rm ghcr.io/bbaliyan/kube-devenv:latest bash -c "
  tofu version && terragrunt --version && kubectl version --client &&
  helm version && aws --version &&
  sops --version && age --version && gitleaks version &&
  trivy --version && shfmt --version && yamlfmt --version &&
  fzf --version && session-manager-plugin --version &&
  ansible-playbook --version
"
```

Or run the smoke test, which checks every tool at once:

```bash
docker run --rm ghcr.io/bbaliyan/kube-devenv:latest /usr/share/kube-devenv/checks/smoke.sh
```

## Version compatibility

The image's `kubectl` minor tracks `k8s_version` in kube-compute (Kubernetes ±1 skew
policy). On container start the banner prints:

```
kube-devenv 0.2.0 · kubectl 1.36.x · tofu 1.12.x · targets k8s 1.36
```

## Renovate

All tool versions in the `Dockerfile` are managed by Renovate. The `renovate.json` in
this repo also serves as the **shared preset** for kube-compute and kube-examples:

```json
{ "extends": ["github>bbaliyan/kube-devenv"] }
```

## License

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE) for bundled tool licenses.
