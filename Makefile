# SPDX-License-Identifier: Apache-2.0
# Course developer targets. All tools run in containers: install nothing on the host.
# `mira` is a download into the gitignored .dev/, not an install.

DOCKER      ?= docker --context colima
# Where labs run; the node image must be there.
LAB_DOCKER  ?= docker --context colima-mira-memory
LAB_CONTEXT ?= colima-mira-memory
# core's home for validate and verify. Not MIRA_LAB_HOME on purpose: the real ~/.mira-lab is never used.
LAB_HOME    ?= $(CURDIR)/.dev/home

VERSION      := $(shell awk '$$1 == "version:" {print $$2}' course.yaml)
IMAGE        := ghcr.io/mirastacklabs-ai/mira-memory-node
MIRA_VERSION := 0.3.0
MIRA         := .dev/mira
MIRA_OS      := $(shell uname -s | tr '[:upper:]' '[:lower:]')
MIRA_ARCH    := $(patsubst x86_64,amd64,$(patsubst aarch64,arm64,$(shell uname -m)))
MIRA_TGZ     := mira_$(MIRA_VERSION)_$(MIRA_OS)_$(MIRA_ARCH).tar.gz
MIRA_URL     := https://github.com/mirastacklabs-ai/mira-lab-core/releases/download/v$(MIRA_VERSION)

# Images are pinned by digest: update tag and digest together.
MDLINT_IMAGE     ?= davidanson/markdownlint-cli2:v0.24.2@sha256:c768e94d8bb161c449bde28f60656929ca1f02c3010a405f65c9cac71563a889
SHELLCHECK_IMAGE ?= koalaman/shellcheck:v0.10.0@sha256:2097951f02e735b613f4a34de20c40f937a6c8f18ecb170612c88c34517221fb
YAMLLINT_IMAGE   ?= cytopia/yamllint:latest@sha256:3e9eb827ab2b12a5ea5f49d4257bb3aca94bba9f1ba427c8bc7f2456385a5204
TAR_IMAGE        ?= debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979

UID_GID := $(shell id -u):$(shell id -g)
RUN      = $(DOCKER) run --rm --user $(UID_GID) -v "$(CURDIR)":/w -w /w

# m8 carries copies of these (lab:file under files/), per docs/plans/labs/m8.md.
M8 := labs/m8-troubleshooting/files
SYNC_M8 := m1-virtual-memory:src/Makefile m3-oom-killer:m3-run m4-memory-leak:src/m4-api.c \
  m5-swap-thrashing:src/m5-db.c m5-swap-thrashing:check-psi.sh

# Writes to host-wide memory knobs: a redirect, tee, sysctl or a C open/fopen for writing; any drop_caches.
HOST_WRITE := (>|tee +(-a +)?)[ "']*/(proc/sys/vm|sys/kernel/mm)/|sysctl +(-[a-z]*w|[^|;]*vm\.[a-z_]+=)|(/proc/sys/vm|/sys/kernel/mm)/[^"]*", *("[wa]|O_WR|O_RDWR)|drop_caches
export HOST_WRITE

# teacher/session-rules.md (without its title) goes into every teacher.md, between markers, before "## Learning goals".
define RULES_AWK
NR == FNR { if (FNR > 1 && (n || length($$0))) rule[++n] = $$0; next }
$$0 == "<!-- session-rules:begin -->" { skip = 1; next }
$$0 == "<!-- session-rules:end -->" { skip = 0; blank = 1; next }
skip { next }
blank { blank = 0; if ($$0 == "") next }
$$0 == "## Learning goals" && !done {
  print "<!-- session-rules:begin -->"
  for (i = 1; i <= n; i++) print rule[i]
  print "<!-- session-rules:end -->"; print ""; done = 1
}
{ print }
END { if (skip || !done) exit 1 }
endef
export RULES_AWK

.DEFAULT_GOAL := help
.PHONY: help lint lint-md lint-sh lint-yaml version-check contract-check sync-m8 sync-m8-check sync-rules sync-rules-check \
        telemetry-flip validate dev-mira \
        image image-smoke course.tar.gz tarball-check verify clean

help: ## Show this help
	@awk 'BEGIN{FS=":.*## "} /^[a-zA-Z0-9_.-]+:.*## /{printf "  \033[36m%-15s\033[0m %s\n",$$1,$$2}' $(MAKEFILE_LIST)

lint: lint-md lint-sh lint-yaml version-check contract-check sync-m8-check sync-rules-check validate ## All checks

lint-md: ## Lint Markdown
	$(RUN) $(MDLINT_IMAGE) "**/*.md"

lint-sh: ## shellcheck every *.sh and every script with a sh shebang under labs/*/files
	@files="$$(for f in labs/*/files/*; do [ -f "$$f" ] || continue; \
	  case "$$f" in (*.sh) echo "$$f" ;; (*) if head -n1 "$$f" | grep -q '^#!.*sh'; then echo "$$f"; fi ;; esac; done)"; \
	if [ -z "$$files" ]; then echo "lint-sh: no scripts"; else echo "lint-sh:" $$files; $(RUN) $(SHELLCHECK_IMAGE) -s sh $$files; fi

lint-yaml: ## Lint YAML
	$(RUN) $(YAMLLINT_IMAGE) --strict course.yaml $(wildcard labs/*/*.yaml labs/*/*.clab.yml .github/workflows/*.yml)

version-check: ## course.yaml version == every topology image tag (== TAG without "v" when TAG is set)
	@test -n "$(VERSION)" || { echo "FAIL: no version in course.yaml"; exit 1; }
	@rc=0; for f in labs/*/*.clab.yml; do \
	  tags="$$(sed -n 's|^ *image: *$(IMAGE):||p' "$$f")"; \
	  [ -n "$$tags" ] || { echo "FAIL: $$f does not use $(IMAGE):<version>"; rc=1; continue; }; \
	  for t in $$tags; do [ "$$t" = "$(VERSION)" ] || { echo "FAIL: $$f image tag $$t != $(VERSION)"; rc=1; }; done; \
	done; \
	if [ -n "$${TAG:-}" ] && [ "$${TAG#v}" != "$(VERSION)" ]; then echo "FAIL: tag $$TAG != version $(VERSION)"; rc=1; fi; \
	exit $$rc

contract-check: ## telemetry off (unless course.yaml has telemetry), defaults.kind, memory: 1Gb, no host-wide writes, src/Makefile identical to m1's
	@rc=0; tel=; if grep -q '^telemetry:' course.yaml; then tel=1; fi; for d in labs/*/; do d=$${d%/}; \
	  [ -n "$$tel" ] || grep -qE '^telemetry: false$$' $$d/lab.yaml || { echo "FAIL: $$d/lab.yaml needs 'telemetry: false'"; rc=1; }; \
	  awk '/^  [a-z]/ {d = ($$1 == "defaults:")} d && /^    kind: linux$$/ {ok=1} END {exit !ok}' $$d/*.clab.yml \
	    || { echo "FAIL: $$d topology needs topology.defaults.kind: linux"; rc=1; }; \
	  awk '/^  [a-z]/ {s = $$1} s == "nodes:" && /^    [a-zA-Z0-9_-]+:/ {n++} s == "nodes:" && /^      memory: 1Gb$$/ {m++} END {exit !(n && n == m)}' $$d/*.clab.yml \
	    || { echo "FAIL: $$d topology needs 'memory: 1Gb' on every node"; rc=1; }; \
	  if [ -d $$d/files ] && grep -rnE "$$HOST_WRITE" $$d/files; then echo "FAIL: $$d/files writes a host-wide memory knob"; rc=1; fi; \
	  if [ -f $$d/files/src/Makefile ]; then cmp labs/m1-virtual-memory/files/src/Makefile $$d/files/src/Makefile \
	    || { echo "FAIL: $$d/files/src/Makefile differs from m1's"; rc=1; }; fi; \
	done; exit $$rc

sync-m8: ## Copy the SYNC_M8 files into m8
	@for p in $(SYNC_M8); do src=labs/$${p%%:*}/files/$${p#*:}; dst=$(M8)/$${p#*:}; \
	  mkdir -p "$$(dirname "$$dst")" && cp "$$src" "$$dst" && echo "$$src -> $$dst" || exit 1; done

sync-m8-check: ## Fail if m8's copies drifted (skips source labs that are not there yet)
	@[ -d labs/m8-troubleshooting ] || exit 0; rc=0; for p in $(SYNC_M8); do \
	  [ -d labs/$${p%%:*} ] || continue; \
	  cmp labs/$${p%%:*}/files/$${p#*:} $(M8)/$${p#*:} || { echo "FAIL: $(M8)/$${p#*:} drifted: make sync-m8"; rc=1; }; \
	done; exit $$rc

sync-rules: ## Write teacher/session-rules.md into every labs/*/teacher.md
	@$(RUN) -e RULES_AWK $(TAR_IMAGE) sh -c 'rc=0; for f in labs/*/teacher.md; do \
	  if awk "$$RULES_AWK" teacher/session-rules.md "$$f" >/tmp/t; then cat /tmp/t >"$$f"; \
	  else echo "FAIL: $$f needs \"## Learning goals\" and paired session-rules markers"; rc=1; fi; \
	done; exit $$rc'

sync-rules-check: ## Fail if a teacher.md's session rules drifted (skips files without markers)
	@$(RUN) -e RULES_AWK $(TAR_IMAGE) sh -c 'rc=0; for f in labs/*/teacher.md; do \
	  grep -q "^<!-- session-rules:" "$$f" || { echo "sync-rules-check: $$f has no markers yet, skipped"; continue; }; \
	  awk "$$RULES_AWK" teacher/session-rules.md "$$f" >/tmp/t && cmp -s /tmp/t "$$f" \
	    || { echo "FAIL: $$f session rules drifted: make sync-rules"; rc=1; }; \
	done; exit $$rc'

telemetry-flip: ## Remove 'telemetry: false' from every labs/*/lab.yaml
	@$(RUN) $(TAR_IMAGE) sh -c 'for f in labs/*/lab.yaml; do \
	  grep -q "^telemetry: false$$" "$$f" || continue; \
	  sed "/^telemetry: false$$/d" "$$f" >/tmp/t && cat /tmp/t >"$$f" && echo "flipped $$f" || exit 1; done'

validate: dev-mira ## core's own validation of every lab
	MIRA_LAB_HOME="$(LAB_HOME)/validate" $(MIRA) course add ./

dev-mira: $(MIRA) ## Download mira into .dev/ (checksum verified)

$(MIRA):
	mkdir -p .dev/dl
	cd .dev/dl && curl -fsSL -o $(MIRA_TGZ) $(MIRA_URL)/$(MIRA_TGZ) \
	  && curl -fsSL -o checksums.txt $(MIRA_URL)/checksums.txt \
	  && grep ' $(MIRA_TGZ)$$' checksums.txt | shasum -a 256 -c - \
	  && tar -xzf $(MIRA_TGZ) mira && mv mira ../mira

image: ## Build the node image and put it where labs run (controller only)
	$(DOCKER) build -t $(IMAGE):$(VERSION) images/node
	@if [ "$(DOCKER)" != "$(LAB_DOCKER)" ]; then echo "load into: $(LAB_DOCKER)"; \
	  $(DOCKER) save $(IMAGE):$(VERSION) | $(LAB_DOCKER) load; fi

image-smoke: ## Smoke test the node image where labs run
	$(LAB_DOCKER) run --rm --privileged --memory 1g $(IMAGE):$(VERSION) sh -c 'free -m && vmstat 1 2 && smem -h >/dev/null && pmap 1 >/dev/null && perf stat -e page-faults true && stress-ng --version && gcc --version && test "$$(cat /proc/1/comm)" = tini'

course.tar.gz: ## Package the course
	$(RUN) -e SOURCE_DATE_EPOCH=$(shell git log -1 --format=%ct) $(TAR_IMAGE) sh -c \
	  'tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@$$SOURCE_DATE_EPOCH --exclude=.DS_Store -czf course.tar.gz course.yaml labs dashboards $(wildcard teacher) LICENSE README.md'

tarball-check: course.tar.gz dev-mira ## Install the packaged course.tar.gz from a fresh home, as `mira course add memory` does
	rm -rf .dev/tarcheck "$(LAB_HOME)/tarcheck" && mkdir -p .dev/tarcheck "$(LAB_HOME)/tarcheck"
	tar -xzf course.tar.gz -C .dev/tarcheck
	MIRA_LAB_HOME="$(LAB_HOME)/tarcheck" $(MIRA) course add .dev/tarcheck

verify: dev-mira ## Replay every lab (start, check, solution, check, destroy)
	MIRA_LAB_HOME="$(LAB_HOME)" $(MIRA) course add ./
	MIRA_LAB_HOME="$(LAB_HOME)" MIRA_DOCKER_CONTEXT=$(LAB_CONTEXT) $(MIRA) lab verify --all --course memory --verbose

clean: ## List the build outputs; remove them by hand
	@ls -d .dev/home .dev/tarcheck course.tar.gz course.tar.gz.sha256 2>/dev/null || true
