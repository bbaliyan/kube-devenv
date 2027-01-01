# SPDX-License-Identifier: Apache-2.0
# kube-devenv — operator toolchain image.
# Builds for linux/amd64 and linux/arm64 via docker buildx.
# All tool versions are managed by Renovate (inline annotations).

# ── kubectl-ate release binaries ──────────────────────────────────────────────
# One stage for each architecture. BuildKit builds only the stage of the target,
# and fails on a checksum mismatch. The version must be the Agent Substrate release
# that the clusters run, so Renovate never merges its update (see renovate.json).

FROM scratch AS kubectl-ate-amd64
ADD --checksum=sha256:249ad8d16424c61bc03a941f47212de70288a212407b95084d058532bced320e --chmod=755 https://github.com/agent-substrate/substrate/releases/download/v1.1.0/kubectl-ate-linux-amd64 /kubectl-ate

FROM scratch AS kubectl-ate-arm64
ADD --checksum=sha256:82f06112165fc7256b7721fbced6b10bce70caa815ff6e85c4d34e52cc0aeca0 --chmod=755 https://github.com/agent-substrate/substrate/releases/download/v1.1.0/kubectl-ate-linux-arm64 /kubectl-ate

# A stage of this file, so there is no image tag to pin.
# hadolint ignore=DL3006
FROM kubectl-ate-${TARGETARCH} AS kubectl-ate

# ── Python and workflow checker release archives ─────────────────────────────
# Ruff, ty, uv and actionlint, pinned by version and SHA256. Renovate updates both
# together (see renovate.json). The install step below unpacks them and fails if a
# version ARG and a URL name different releases. Ruff, ty and uv are the static musl
# builds: the amd64 glibc builds of Ruff and uv segfaulted under QEMU emulation.

FROM scratch AS fast-tools-amd64
ADD --checksum=sha256:fdd7fac9ac7658db5c045c6683438e08e3f524f9bad68ed7e898b96e3915b96e https://github.com/astral-sh/ruff/releases/download/0.17.8/ruff-x86_64-unknown-linux-musl.tar.gz /ruff.tar.gz
ADD --checksum=sha256:5e399a0d6299b2781657aa3fe1602d3ec18d47a39a262dd31f00be56be0a0023 https://github.com/astral-sh/ty/releases/download/1.5.0/ty-x86_64-unknown-linux-musl.tar.gz /ty.tar.gz
ADD --checksum=sha256:fc144c577172cbfa374cba6d7c5495007e9d176cc8eea57b028797e8cce817d5 https://github.com/astral-sh/uv/releases/download/0.13.17/uv-x86_64-unknown-linux-musl.tar.gz /uv.tar.gz
ADD --checksum=sha256:8aca8db96f1b94770f1b0d72b6dddcb1ebb8123cb3712530b08cc387b349a3d8 https://github.com/rhysd/actionlint/releases/download/v1.7.12/actionlint_1.7.12_linux_amd64.tar.gz /actionlint.tar.gz

FROM scratch AS fast-tools-arm64
ADD --checksum=sha256:4c2f3c40d424e66fb888fad9b4fdae1f08459f45ddd09bb5b517cbdeac41e2aa https://github.com/astral-sh/ruff/releases/download/0.17.8/ruff-aarch64-unknown-linux-musl.tar.gz /ruff.tar.gz
ADD --checksum=sha256:d346323aa67b1d38c0f4479ba7d649058e3affa90287ea03a42788a93dc2e431 https://github.com/astral-sh/ty/releases/download/1.5.0/ty-aarch64-unknown-linux-musl.tar.gz /ty.tar.gz
ADD --checksum=sha256:3dbbf7b37a9d0af4522ac710a56b76217ee99679f4aded4b1ceb6f72ee37d825 https://github.com/astral-sh/uv/releases/download/0.13.17/uv-aarch64-unknown-linux-musl.tar.gz /uv.tar.gz
ADD --checksum=sha256:325e971b6ba9bfa504672e29be93c24981eeb1c07576d730e9f7c8805afff0c6 https://github.com/rhysd/actionlint/releases/download/v1.7.12/actionlint_1.7.12_linux_arm64.tar.gz /actionlint.tar.gz

# hadolint ignore=DL3006
FROM fast-tools-${TARGETARCH} AS fast-tools

# ── Release binaries pinned by SHA256 ─────────────────────────────────────────
# tofu, terragrunt, sops and helm-unittest. Renovate updates the version and the
# checksum together (see renovate.json).

FROM scratch AS tools-amd64
ADD --checksum=sha256:6edc1135bf241ebed97821e0e818fdc0ce4e374e1650af6591002811b3a8b09c https://github.com/opentofu/opentofu/releases/download/v1.13.14/tofu_1.13.14_linux_amd64.tar.gz /tofu.tar.gz
ADD --checksum=sha256:333353b0cf5de257062f8794028f6dafe3c321782776b3ae8462954afa740bf7 https://github.com/gruntwork-io/terragrunt/releases/download/v1.2.4/terragrunt_linux_amd64 /terragrunt
ADD --checksum=sha256:e5bec3346a873ae91d871550f3e698c1aad962aff462a080e40f25fde17fef6b https://github.com/getsops/sops/releases/download/v3.13.3/sops-v3.13.3.linux.amd64 /sops
ADD --checksum=sha256:086174ce86e866266a70d1144764a8eac7dc04b9825141df09df0900773b040a https://github.com/helm-unittest/helm-unittest/releases/download/v1.3.0/helm-unittest-linux-amd64-1.3.0.tgz /helm-unittest.tgz

FROM scratch AS tools-arm64
ADD --checksum=sha256:e266cf6a58b8e03c4ea49c1a8e56b764864f95ce2235cfbd56bf67478bf112fa https://github.com/opentofu/opentofu/releases/download/v1.13.14/tofu_1.13.14_linux_arm64.tar.gz /tofu.tar.gz
ADD --checksum=sha256:4dcd248653a7570030e2c8ef9df81473ed0fb22854cc792a39710a43567d5539 https://github.com/gruntwork-io/terragrunt/releases/download/v1.2.4/terragrunt_linux_arm64 /terragrunt
ADD --checksum=sha256:53b0abacd38ef1b12a66d6c100956691b9cefce018d91f81e73ddf7438b94d77 https://github.com/getsops/sops/releases/download/v3.13.3/sops-v3.13.3.linux.arm64 /sops
ADD --checksum=sha256:166bb056a03bd3d06bd7621157c01a3d386b17461a0a0f776311fe2670346e52 https://github.com/helm-unittest/helm-unittest/releases/download/v1.3.0/helm-unittest-linux-arm64-1.3.0.tgz /helm-unittest.tgz

# hadolint ignore=DL3006
FROM tools-${TARGETARCH} AS tools

# The official kubectl image, pinned by the digest of its multi-arch index.
FROM registry.k8s.io/kubectl:v1.38.0@sha256:7e9c684fa950b451d3e0a1a70f58ed5896873280819abdf83987bddbac65e9c5 AS kubectl

FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

LABEL org.opencontainers.image.source="https://github.com/bbaliyan/kube-devenv"
LABEL org.opencontainers.image.description="Operator toolchain image for the kube-compute platform (tofu, terragrunt, kubectl, kubectl-ate, helm, aws, sops, age, gh, trivy, yamlfmt, fzf, session-manager-plugin, ansible-core with ansible-lint, boto3 and the amazon.aws, ansible.windows and ansible.posix collections, make, uv, the Python checkers ruff and ty, and the commit-tier linters actionlint, shellcheck, hadolint, kubeconform, yamllint, promtool, chart-testing and helm-unittest, tflint with the AWS ruleset, terraform-docs, with shared check scripts)"
LABEL org.opencontainers.image.licenses="Apache-2.0"

SHELL ["/bin/bash", "-euo", "pipefail", "-c"]

# debian:trixie-slim ships no locale data (the `locales` package is stripped
# to save size), so any LANG/LC_ALL a host terminal forwards in (e.g. a macOS
# en_US.UTF-8) fails to initialize here — breaks ansible-playbook outright
# ("could not initialize the preferred locale") and would silently affect any
# other locale-sensitive tool. C.UTF-8 is glibc's built-in fallback: full
# UTF-8 support, no locale-gen needed, always present. Set unconditionally so
# behavior doesn't depend on what the calling shell happens to forward.
ENV LANG=C.UTF-8
ENV LC_ALL=C.UTF-8

# BuildKit injects TARGETARCH ("amd64" or "arm64") automatically.
ARG TARGETARCH

# ── Tool versions (Renovate-managed) ──────────────────────────────────────────
# A tool without a checksum or a signature check is pinned by the version in its
# download URL only. apt packages and pip dependencies of the pinned packages
# float, so that a rebuild takes their security fixes.

# renovate: datasource=github-releases depName=opentofu/opentofu
ARG TOFU_VERSION=1.13.14

# Held at 1.1.3 — see renovate.json. 1.1.4 fails to load AWS config whenever a
# CA bundle is configured (AWS_CA_BUNDLE, or ca_bundle in the shared config),
# with "unable to add custom RootCAs HTTPClient, has no WithTransportOptions,
# *http.Client". Every terragrunt command dies before reaching tofu, so any
# consumer behind a TLS-inspecting proxy cannot run at all.
# renovate: datasource=github-releases depName=gruntwork-io/terragrunt
ARG TERRAGRUNT_VERSION=1.2.4

# renovate: datasource=github-releases depName=hashicorp/packer
ARG PACKER_VERSION=1.16.3

# renovate: datasource=github-releases depName=kubernetes/kubernetes
ARG KUBECTL_VERSION=1.38.0

# renovate: datasource=github-releases depName=helm/helm
ARG HELM_VERSION=4.3.3

# renovate: datasource=github-releases depName=getsops/sops
ARG SOPS_VERSION=3.13.3

# renovate: datasource=github-releases depName=FiloSottile/age
ARG AGE_VERSION=1.4.0

# renovate: datasource=github-releases depName=cli/cli
ARG GH_VERSION=2.108.0

# renovate: datasource=github-releases depName=gitleaks/gitleaks
ARG GITLEAKS_VERSION=8.30.1

# renovate: datasource=github-releases depName=aquasecurity/trivy
ARG TRIVY_VERSION=0.77.0

# renovate: datasource=github-releases depName=google/yamlfmt
ARG YAMLFMT_VERSION=0.21.0

# renovate: datasource=github-releases depName=mvdan/sh
ARG SHFMT_VERSION=3.15.0

# renovate: datasource=github-releases depName=koalaman/shellcheck
ARG SHELLCHECK_VERSION=0.12.0

# renovate: datasource=github-releases depName=hadolint/hadolint
ARG HADOLINT_VERSION=2.16.1

# renovate: datasource=github-releases depName=yannh/kubeconform
ARG KUBECONFORM_VERSION=0.8.0

# promtool ships inside the Prometheus release tarball.
# renovate: datasource=github-releases depName=prometheus/prometheus
ARG PROMETHEUS_VERSION=3.17.0

# renovate: datasource=github-releases depName=helm/chart-testing
ARG CHART_TESTING_VERSION=3.15.0

# renovate: datasource=github-releases depName=helm-unittest/helm-unittest
ARG HELM_UNITTEST_VERSION=1.3.0

# renovate: datasource=github-releases depName=terraform-linters/tflint
ARG TFLINT_VERSION=0.66.0

# The AWS ruleset is baked in so `tflint` needs no `tflint --init` and no
# download from GitHub at run time.
# renovate: datasource=github-releases depName=terraform-linters/tflint-ruleset-aws
ARG TFLINT_RULESET_AWS_VERSION=0.50.0

# renovate: datasource=github-releases depName=terraform-docs/terraform-docs
ARG TERRAFORM_DOCS_VERSION=0.25.1

# renovate: datasource=pypi depName=pre-commit
ARG PRE_COMMIT_VERSION=4.7.0

# renovate: datasource=pypi depName=pyyaml
ARG PYYAML_VERSION=6.0.5

# renovate: datasource=pypi depName=packaging
ARG PACKAGING_VERSION=26.4

# AWS publishes no checksum file that Renovate can follow, so the versioned URL
# is the pin for these two.
# renovate: datasource=github-tags depName=aws/aws-cli
ARG AWS_CLI_VERSION=2.44.9

# renovate: datasource=github-tags depName=aws/session-manager-plugin versioning=loose
ARG SESSION_MANAGER_PLUGIN_VERSION=1.2.936.0

# renovate: datasource=pypi depName=yamllint
ARG YAMLLINT_VERSION=1.38.0

# yamale is what `ct lint` validates Chart.yaml with.
# renovate: datasource=pypi depName=yamale
ARG YAMALE_VERSION=6.1.0

# ansible-core 2.20+ requires Python >=3.12 -- was pinned to the 2.19 line
# while the base image was debian:bookworm-slim (system python3 3.11). Now
# unblocked: the base image is debian:trixie-slim (python3 3.13), confirmed
# against a real build (ansible-core 2.21.2 installs and runs clean).
# renovate: datasource=pypi depName=ansible-core
ARG ANSIBLE_CORE_VERSION=2.22.1

# renovate: datasource=pypi depName=ansible-lint
ARG ANSIBLE_LINT_VERSION=26.11.1

# botocore is not pinned: boto3 constrains it to a matching release.
# renovate: datasource=pypi depName=boto3
ARG BOTO3_VERSION=1.45.11

# renovate: datasource=galaxy-collection depName=amazon.aws
ARG AMAZON_AWS_VERSION=11.5.2

# renovate: datasource=galaxy-collection depName=ansible.windows
ARG ANSIBLE_WINDOWS_VERSION=3.9.2

# renovate: datasource=galaxy-collection depName=ansible.posix
ARG ANSIBLE_POSIX_VERSION=2.2.2

# ── Base OS packages ───────────────────────────────────────────────────────────
# dnsutils: provides nsupdate, which kube-compute's dns-registration module
# shells out to via a local-exec provisioner during `tofu apply`/`destroy` —
# without it, apply fails at that step with a plain "command not found".
# xorriso: Packer builds the disc of cd_files and cd_content with it (for example a
# kickstart on a disc labelled OEMDRV). Without it, such a build fails before it starts.

RUN apt-get update && apt-get install -y --no-install-recommends \
    bats \
    ca-certificates \
    curl \
    dnsutils \
    git \
    gnupg \
    jq \
    less \
    make \
    openssh-client \
    python3 \
    python3-pip \
    python3-venv \
    unzip \
    xorriso \
    && rm -rf /var/lib/apt/lists/*

# pre-commit + pyyaml. Debian owns the system `packaging` and pip cannot uninstall
# it (no RECORD file), so pip installs its own copy beside it instead.
RUN pip3 install --no-cache-dir --break-system-packages --ignore-installed \
    "packaging==${PACKAGING_VERSION}" \
    "pre-commit==${PRE_COMMIT_VERSION}" \
    "pyyaml==${PYYAML_VERSION}"

# ── OpenTofu ──────────────────────────────────────────────────────────────────
# The version check fails the build if the ARG and the URLs name different
# releases. The same holds for the other tools from the pinned stages.

RUN --mount=type=bind,from=tools,target=/mnt/tools \
    tar -xzf /mnt/tools/tofu.tar.gz --no-same-owner -C /usr/local/bin tofu \
    && tofu version | grep -Fx "OpenTofu v${TOFU_VERSION}"

# ── Terragrunt ────────────────────────────────────────────────────────────────

RUN --mount=type=bind,from=tools,target=/mnt/tools \
    install -m 755 /mnt/tools/terragrunt /usr/local/bin/terragrunt \
    && terragrunt --version | grep -E "v?${TERRAGRUNT_VERSION}$"

# ── Packer ────────────────────────────────────────────────────────────────────

RUN curl -fsSL "https://releases.hashicorp.com/packer/${PACKER_VERSION}/packer_${PACKER_VERSION}_linux_${TARGETARCH}.zip" \
    -o /tmp/packer.zip \
    && unzip -q /tmp/packer.zip -d /usr/local/bin \
    && rm /tmp/packer.zip \
    && chmod +x /usr/local/bin/packer \
    && packer version

# ── kubectl ───────────────────────────────────────────────────────────────────

COPY --from=kubectl /bin/kubectl /usr/local/bin/kubectl
RUN kubectl version --client | grep -Fx "Client Version: v${KUBECTL_VERSION}"

# ── kubectl-ate ───────────────────────────────────────────────────────────────
# The `kubectl ate` plugin of Agent Substrate. The binary comes from the stages at
# the top of this file. The version check fails the build if this ARG and the URLs
# name different releases.

# renovate: datasource=github-releases depName=agent-substrate/substrate
ARG KUBECTL_ATE_VERSION=v1.1.0

COPY --from=kubectl-ate /kubectl-ate /usr/local/bin/kubectl-ate
RUN kubectl ate --version | grep -F "version ${KUBECTL_ATE_VERSION} "

# ── Helm ──────────────────────────────────────────────────────────────────────
# Helm releases carry signatures and no checksum that Renovate can follow. The
# build verifies the signature with the maintainer keys, pinned to one commit.

ADD --checksum=sha256:5de12e8dca75f8a72d1ad4e9a05a6f9de0356ee520bf0bd703bd2d37a536e85b https://raw.githubusercontent.com/helm/helm/5638c35399464b6432ba81b92a341218991efa5c/KEYS /tmp/helm-keys

RUN _file="helm-v${HELM_VERSION}-linux-${TARGETARCH}.tar.gz" \
    && GNUPGHOME="$(mktemp -d)" && export GNUPGHOME \
    && gpg --batch --quiet --import /tmp/helm-keys \
    && curl -fsSL "https://get.helm.sh/${_file}" -o /tmp/helm.tar.gz \
    && curl -fsSL "https://github.com/helm/helm/releases/download/v${HELM_VERSION}/${_file}.asc" -o /tmp/helm.tar.gz.asc \
    && gpg --batch --verify /tmp/helm.tar.gz.asc /tmp/helm.tar.gz \
    && tar -xzf /tmp/helm.tar.gz --strip-components=1 -C /usr/local/bin "linux-${TARGETARCH}/helm" \
    && rm -rf "$GNUPGHOME" /tmp/helm-keys /tmp/helm.tar.gz /tmp/helm.tar.gz.asc \
    && helm version

# ── SOPS ──────────────────────────────────────────────────────────────────────

RUN --mount=type=bind,from=tools,target=/mnt/tools \
    install -m 755 /mnt/tools/sops /usr/local/bin/sops \
    && sops --version --disable-version-check | grep -F "sops ${SOPS_VERSION}"

# ── age ───────────────────────────────────────────────────────────────────────
# age uses "arm64" not "aarch64"; TARGETARCH already matches.

RUN curl -fsSL "https://github.com/FiloSottile/age/releases/download/v${AGE_VERSION}/age-v${AGE_VERSION}-linux-${TARGETARCH}.tar.gz" \
    | tar -xz --strip-components=1 -C /usr/local/bin age/age age/age-keygen \
    && age --version

# ── GitHub CLI ────────────────────────────────────────────────────────────────

RUN curl -fsSL "https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_linux_${TARGETARCH}.tar.gz" \
    | tar -xz --strip-components=2 -C /usr/local/bin "gh_${GH_VERSION}_linux_${TARGETARCH}/bin/gh" \
    && gh --version

# ── Gitleaks ──────────────────────────────────────────────────────────────────
# Gitleaks uses "x64" on amd64 and "arm64" on arm64.

RUN _arch=$([ "${TARGETARCH}" = "amd64" ] && echo "x64" || echo "arm64") \
    && curl -fsSL "https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}/gitleaks_${GITLEAKS_VERSION}_linux_${_arch}.tar.gz" \
    | tar -xz -C /usr/local/bin gitleaks \
    && gitleaks version

# ── Trivy ─────────────────────────────────────────────────────────────────────
# Trivy uses "64bit" on amd64 and "ARM64" on arm64.

RUN _arch=$([ "${TARGETARCH}" = "amd64" ] && echo "64bit" || echo "ARM64") \
    && curl -fsSL "https://github.com/aquasecurity/trivy/releases/download/v${TRIVY_VERSION}/trivy_${TRIVY_VERSION}_Linux-${_arch}.tar.gz" \
    | tar -xz -C /usr/local/bin trivy \
    && trivy --version

# ── yamlfmt ───────────────────────────────────────────────────────────────────

RUN curl -fsSL "https://github.com/google/yamlfmt/releases/download/v${YAMLFMT_VERSION}/yamlfmt_${YAMLFMT_VERSION}_Linux_$([ "${TARGETARCH}" = "amd64" ] && echo "x86_64" || echo "arm64").tar.gz" \
    | tar -xz -C /usr/local/bin yamlfmt \
    && yamlfmt --version

# ── shfmt ─────────────────────────────────────────────────────────────────────

RUN curl -fsSL "https://github.com/mvdan/sh/releases/download/v${SHFMT_VERSION}/shfmt_v${SHFMT_VERSION}_linux_${TARGETARCH}" \
    -o /usr/local/bin/shfmt \
    && chmod +x /usr/local/bin/shfmt \
    && shfmt --version

# ── Python and workflow checks ────────────────────────────────────────────────
# The archives come from the fast-tools stages at the top of this file.

# renovate: datasource=github-releases depName=astral-sh/ruff
ARG RUFF_VERSION=0.17.8

# renovate: datasource=github-releases depName=astral-sh/ty
ARG TY_VERSION=1.5.0

# renovate: datasource=github-releases depName=astral-sh/uv
ARG UV_VERSION=0.13.17

# renovate: datasource=github-releases depName=rhysd/actionlint
ARG ACTIONLINT_VERSION=1.7.12

RUN --mount=type=bind,from=fast-tools,target=/mnt/fast-tools \
    _arch=$([ "${TARGETARCH}" = "amd64" ] && echo "x86_64" || echo "aarch64") \
    && for _tool in ruff ty; do \
         tar -xzf "/mnt/fast-tools/${_tool}.tar.gz" --no-same-owner --strip-components=1 \
           -C /usr/local/bin "${_tool}-${_arch}-unknown-linux-musl/${_tool}"; \
       done \
    && tar -xzf /mnt/fast-tools/uv.tar.gz --no-same-owner --strip-components=1 \
       -C /usr/local/bin "uv-${_arch}-unknown-linux-musl/uv" "uv-${_arch}-unknown-linux-musl/uvx" \
    && tar -xzf /mnt/fast-tools/actionlint.tar.gz --no-same-owner -C /usr/local/bin actionlint \
    && ruff --version | grep -E "^ruff ${RUFF_VERSION}( |$)" \
    && ty --version | grep -E "^ty ${TY_VERSION}( |$)" \
    && uv --version | grep -E "^uv ${UV_VERSION}( |$)" \
    && uvx --version \
    && actionlint -version | grep -E "^v?${ACTIONLINT_VERSION}$"

# ── fzf ───────────────────────────────────────────────────────────────────────

# renovate: datasource=github-releases depName=junegunn/fzf
ARG FZF_VERSION=0.76.0

RUN curl -fsSL "https://github.com/junegunn/fzf/releases/download/v${FZF_VERSION}/fzf-${FZF_VERSION}-linux_${TARGETARCH}.tar.gz" \
    | tar -xz -C /usr/local/bin fzf \
    && fzf --version

# ── Commit-tier linters ───────────────────────────────────────────────────────
# The tools `make test-commit` calls in the spokes. Pinned here so a fix reaches
# every spoke by bumping one image pin.

RUN _arch=$([ "${TARGETARCH}" = "amd64" ] && echo "x86_64" || echo "aarch64") \
    && curl -fsSL "https://github.com/koalaman/shellcheck/releases/download/v${SHELLCHECK_VERSION}/shellcheck-v${SHELLCHECK_VERSION}.linux.${_arch}.tar.gz" \
    | tar -xz --strip-components=1 -C /usr/local/bin "shellcheck-v${SHELLCHECK_VERSION}/shellcheck" \
    && shellcheck --version

RUN _arch=$([ "${TARGETARCH}" = "amd64" ] && echo "x86_64" || echo "arm64") \
    && curl -fsSL "https://github.com/hadolint/hadolint/releases/download/v${HADOLINT_VERSION}/hadolint-linux-${_arch}" \
       -o /usr/local/bin/hadolint \
    && chmod +x /usr/local/bin/hadolint \
    && hadolint --version

RUN curl -fsSL "https://github.com/yannh/kubeconform/releases/download/v${KUBECONFORM_VERSION}/kubeconform-linux-${TARGETARCH}.tar.gz" \
    | tar -xz -C /usr/local/bin kubeconform \
    && kubeconform -v

RUN curl -fsSL "https://github.com/prometheus/prometheus/releases/download/v${PROMETHEUS_VERSION}/prometheus-${PROMETHEUS_VERSION}.linux-${TARGETARCH}.tar.gz" \
    | tar -xz --strip-components=1 -C /usr/local/bin "prometheus-${PROMETHEUS_VERSION}.linux-${TARGETARCH}/promtool" \
    && promtool --version

# ct reads its schema and lint config from /etc/ct.
RUN mkdir -p /tmp/ct /etc/ct \
    && curl -fsSL "https://github.com/helm/chart-testing/releases/download/v${CHART_TESTING_VERSION}/chart-testing_${CHART_TESTING_VERSION}_linux_${TARGETARCH}.tar.gz" \
    | tar -xz -C /tmp/ct \
    && mv /tmp/ct/ct /usr/local/bin/ct \
    && mv /tmp/ct/etc/* /etc/ct/ \
    && rm -rf /tmp/ct \
    && ct version

RUN pip3 install --no-cache-dir --break-system-packages \
    "yamllint==${YAMLLINT_VERSION}" \
    "yamale==${YAMALE_VERSION}" \
    && yamllint --version

# Plugins install per user by default; a system path lets any user find it.
ENV HELM_PLUGINS=/usr/share/helm/plugins
RUN --mount=type=bind,from=tools,target=/mnt/tools \
    mkdir -p "${HELM_PLUGINS}/helm-unittest" \
    && tar -xzf /mnt/tools/helm-unittest.tgz --no-same-owner -C "${HELM_PLUGINS}/helm-unittest" \
    && helm plugin list | grep -E "^unittest[[:space:]]+${HELM_UNITTEST_VERSION}[[:space:]]" \
    && helm unittest --help >/dev/null

# ── tflint and terraform-docs ─────────────────────────────────────────────────
# tflint looks for plugins in TFLINT_PLUGIN_DIR, so a system path lets any user
# find the AWS ruleset. A .tflint.hcl that enables the plugin without `source`
# and `version` uses this baked copy.

ENV TFLINT_PLUGIN_DIR=/usr/share/tflint/plugins
RUN mkdir -p "${TFLINT_PLUGIN_DIR}" \
    && curl -fsSL "https://github.com/terraform-linters/tflint/releases/download/v${TFLINT_VERSION}/tflint_linux_${TARGETARCH}.zip" \
       -o /tmp/tflint.zip \
    && unzip -q /tmp/tflint.zip -d /usr/local/bin tflint \
    && rm /tmp/tflint.zip \
    && curl -fsSL "https://github.com/terraform-linters/tflint-ruleset-aws/releases/download/v${TFLINT_RULESET_AWS_VERSION}/tflint-ruleset-aws_linux_${TARGETARCH}.zip" \
       -o /tmp/tflint-ruleset-aws.zip \
    && unzip -q /tmp/tflint-ruleset-aws.zip -d "${TFLINT_PLUGIN_DIR}" tflint-ruleset-aws \
    && rm /tmp/tflint-ruleset-aws.zip \
    && chmod 755 /usr/local/bin/tflint "${TFLINT_PLUGIN_DIR}/tflint-ruleset-aws" \
    && tflint --version

RUN curl -fsSL "https://github.com/terraform-docs/terraform-docs/releases/download/v${TERRAFORM_DOCS_VERSION}/terraform-docs-v${TERRAFORM_DOCS_VERSION}-linux-${TARGETARCH}.tar.gz" \
    | tar -xz -C /usr/local/bin terraform-docs \
    && terraform-docs --version

# ── AWS CLI v2 ────────────────────────────────────────────────────────────────
# AWS uses "x86_64" on amd64 and "aarch64" on arm64.

RUN _arch=$([ "${TARGETARCH}" = "amd64" ] && echo "x86_64" || echo "aarch64") \
    && curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${_arch}-${AWS_CLI_VERSION}.zip" -o /tmp/awscli.zip \
    && unzip -q /tmp/awscli.zip -d /tmp \
    && /tmp/aws/install \
    && rm -rf /tmp/aws /tmp/awscli.zip \
    && aws --version | grep -E "^aws-cli/${AWS_CLI_VERSION} "

# ── AWS Session Manager Plugin ────────────────────────────────────────────────
RUN _pkg=$([ "${TARGETARCH}" = "amd64" ] && echo "ubuntu_64bit" || echo "ubuntu_arm64") \
    && curl -fsSL "https://s3.amazonaws.com/session-manager-downloads/plugin/${SESSION_MANAGER_PLUGIN_VERSION}/${_pkg}/session-manager-plugin.deb" \
       -o /tmp/session-manager-plugin.deb \
    && dpkg -i /tmp/session-manager-plugin.deb \
    && rm /tmp/session-manager-plugin.deb \
    && session-manager-plugin --version | grep -Fx "${SESSION_MANAGER_PLUGIN_VERSION}"

# ── Ansible ──────────────────────────────────────────────────────────────────
# kube-compute's node-bootstrap module triggers `ansible-playbook` via a
# Terraform local-exec provisioner during `terragrunt apply` — this image is
# where that apply runs, so ansible-core must be present here or apply fails
# at the local-exec step with a plain "command not found".
# boto3 and the amazon.aws and ansible.windows collections are baked in too,
# so a playbook that reaches AWS nodes over Session Manager (the aws_ssm
# connection lives in amazon.aws, with session-manager-plugin above as its
# transport) runs with no install step. ansible.posix adds the profile_tasks
# and timer callbacks, which time each step of a run. The collections go to
# /usr/share/ansible/collections, on ansible's default collections path. A
# repo that sets collections_path or ANSIBLE_COLLECTIONS_PATH replaces that
# default, so it must leave it unset or list this directory itself.

RUN pip3 install --no-cache-dir --break-system-packages \
    "ansible-core==${ANSIBLE_CORE_VERSION}" \
    "ansible-lint==${ANSIBLE_LINT_VERSION}" \
    "boto3==${BOTO3_VERSION}" \
    && ansible-playbook --version \
    && ansible-lint --version \
    && python3 -c "import boto3, botocore"

RUN ansible-galaxy collection install \
    "amazon.aws:==${AMAZON_AWS_VERSION}" \
    "ansible.windows:==${ANSIBLE_WINDOWS_VERSION}" \
    "ansible.posix:==${ANSIBLE_POSIX_VERSION}" \
    -p /usr/share/ansible/collections \
    && ansible-galaxy collection list

# ── Operator verb-scripts ─────────────────────────────────────────────────────

COPY scripts/ /usr/local/bin/
RUN chmod +x /usr/local/bin/kube-* /usr/local/bin/select-folder 2>/dev/null || true

# ── VS Code tasks ─────────────────────────────────────────────────────────────

COPY tasks/ /usr/share/kube-devenv/tasks/

# ── Shared check scripts ──────────────────────────────────────────────────────
# Spokes call these from their Makefile at this fixed path. The smoke test fails
# the build when any tool in tools.txt is missing or does not run.

COPY checks/ /usr/share/kube-devenv/checks/
RUN chmod +x /usr/share/kube-devenv/checks/*.sh \
    && /usr/share/kube-devenv/checks/smoke.sh

# ── Version metadata ──────────────────────────────────────────────────────────
# Renovate-pinned tool versions as OCI labels — a per-image, offline-readable
# dependency matrix (`docker inspect` / `crane config`, no registry UI or repo
# access needed).

LABEL io.kube-devenv.version.tofu="${TOFU_VERSION}" \
      io.kube-devenv.version.terragrunt="${TERRAGRUNT_VERSION}" \
      io.kube-devenv.version.packer="${PACKER_VERSION}" \
      io.kube-devenv.version.kubectl="${KUBECTL_VERSION}" \
      io.kube-devenv.version.kubectl-ate="${KUBECTL_ATE_VERSION}" \
      io.kube-devenv.version.helm="${HELM_VERSION}" \
      io.kube-devenv.version.sops="${SOPS_VERSION}" \
      io.kube-devenv.version.age="${AGE_VERSION}" \
      io.kube-devenv.version.gh="${GH_VERSION}" \
      io.kube-devenv.version.gitleaks="${GITLEAKS_VERSION}" \
      io.kube-devenv.version.trivy="${TRIVY_VERSION}" \
      io.kube-devenv.version.yamlfmt="${YAMLFMT_VERSION}" \
      io.kube-devenv.version.shfmt="${SHFMT_VERSION}" \
      io.kube-devenv.version.ruff="${RUFF_VERSION}" \
      io.kube-devenv.version.ty="${TY_VERSION}" \
      io.kube-devenv.version.uv="${UV_VERSION}" \
      io.kube-devenv.version.actionlint="${ACTIONLINT_VERSION}" \
      io.kube-devenv.version.fzf="${FZF_VERSION}" \
      io.kube-devenv.version.shellcheck="${SHELLCHECK_VERSION}" \
      io.kube-devenv.version.hadolint="${HADOLINT_VERSION}" \
      io.kube-devenv.version.kubeconform="${KUBECONFORM_VERSION}" \
      io.kube-devenv.version.promtool="${PROMETHEUS_VERSION}" \
      io.kube-devenv.version.chart-testing="${CHART_TESTING_VERSION}" \
      io.kube-devenv.version.helm-unittest="${HELM_UNITTEST_VERSION}" \
      io.kube-devenv.version.tflint="${TFLINT_VERSION}" \
      io.kube-devenv.version.tflint-ruleset-aws="${TFLINT_RULESET_AWS_VERSION}" \
      io.kube-devenv.version.terraform-docs="${TERRAFORM_DOCS_VERSION}" \
      io.kube-devenv.version.aws-cli="${AWS_CLI_VERSION}" \
      io.kube-devenv.version.session-manager-plugin="${SESSION_MANAGER_PLUGIN_VERSION}" \
      io.kube-devenv.version.yamllint="${YAMLLINT_VERSION}" \
      io.kube-devenv.version.ansible-core="${ANSIBLE_CORE_VERSION}" \
      io.kube-devenv.version.ansible-lint="${ANSIBLE_LINT_VERSION}" \
      io.kube-devenv.version.boto3="${BOTO3_VERSION}" \
      io.kube-devenv.version.amazon-aws="${AMAZON_AWS_VERSION}" \
      io.kube-devenv.version.ansible-windows="${ANSIBLE_WINDOWS_VERSION}" \
      io.kube-devenv.version.ansible-posix="${ANSIBLE_POSIX_VERSION}"

ARG KUBE_DEVENV_VERSION=v0.1.0
ENV KUBE_DEVENV_VERSION=${KUBE_DEVENV_VERSION}

RUN mkdir -p /etc/kube-devenv \
    && printf '%s\n' "${KUBE_DEVENV_VERSION}" > /etc/kube-devenv/VERSION

# ── Startup banner ────────────────────────────────────────────────────────────

RUN printf '#!/bin/bash\necho "kube-devenv %s · kubectl %s · tofu %s · targets k8s %s"\n' \
    "${KUBE_DEVENV_VERSION}" "${KUBECTL_VERSION}" "${TOFU_VERSION}" \
    "$(echo "${KUBECTL_VERSION}" | cut -d. -f1-2)" \
    > /etc/profile.d/kube-devenv-banner.sh \
    && chmod +x /etc/profile.d/kube-devenv-banner.sh

WORKDIR /workspace
