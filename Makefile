SHELL := bash
.SHELLFLAGS := -eu -o pipefail -c

SCRIPTS := $(shell find scripts checks tests .github/scripts -type f -name '*.sh' -o -type f -path 'scripts/kube-*' -o -type f -path scripts/select-folder | sort -u)
IMAGE   ?= kube-devenv:local

.PHONY: test-commit test-checks test-integration lint-shell lint-dockerfile secrets pipeline-lint trivyignore-expiry scan-image scan-candidate

test-commit: lint-shell lint-dockerfile secrets pipeline-lint trivyignore-expiry

lint-shell:
	shellcheck -S warning $(SCRIPTS)

lint-dockerfile:
	hadolint Dockerfile

secrets:
	checks/secrets.sh . "$(BASE_REF)"

pipeline-lint:
	checks/pipeline-lint.sh .

test-checks:
	tests/checks.sh
	tests/verbs.sh
	tests/tools.sh

test-integration:
	docker build -t $(IMAGE) .
	docker run --rm -v "$(CURDIR)":/workspace $(IMAGE) make test-checks

trivyignore-expiry:
	checks/check-trivyignore.sh .trivyignore

# Fails on a CRITICAL finding that has a fix and is not in .trivyignore.
# CANDIDATES holds the image archives to scan.
scan-candidate:
	test -n "$(CANDIDATES)"
	for candidate in $(CANDIDATES); do \
	  trivy image --input "$$candidate" --scanners vuln --severity CRITICAL \
	    --ignore-unfixed --ignorefile .trivyignore --exit-code 1; \
	done

scan-image: trivyignore-expiry
	.github/scripts/scan-image.sh
