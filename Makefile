# Use the host linker for the system SQLite and libsodium ABI.
export LEAN_CC := gcc
TOOLCHAIN_ROOT ?= $(if $(wildcard /workspace/.toolchains/lean-4.37.0-linux),/workspace/.toolchains,$(HOME)/.local/share/webmcp-id)
TOOLCHAIN ?= $(TOOLCHAIN_ROOT)/lean-4.37.0-linux
ifneq ($(wildcard $(TOOLCHAIN)/bin/lean),)
export PATH := $(TOOLCHAIN)/bin:$(PATH)
endif
LAKE = lake -R -K leanlib="$$(lean --print-prefix)/lib"

.PHONY: build check demo release interop exercise source-bundle candidate
build:
	$(LAKE) build agent-id

check:
	$(LAKE) build agent-id acceptance
	$(LAKE) env lean Proofs.lean > .lake/build/proofs.txt
	cat .lake/build/proofs.txt
	! grep -F sorryAx .lake/build/proofs.txt
	.lake/build/bin/acceptance
	.lake/build/bin/agent-id doctor
	.lake/build/bin/agent-id demo

demo: build
	.lake/build/bin/agent-id demo

exercise: build
	bash scripts/exercise.sh

interop: build
	npm run build
	node scripts/interop.mjs

source-bundle:
	bash scripts/source-bundle.sh

candidate: source-bundle
	bash scripts/check-candidate.sh

release: check
	test "$$(uname -sm)" = "Linux x86_64"
	mkdir -p .lake/release
	install -m 0755 -s .lake/build/bin/agent-id .lake/release/agent-id
	.lake/release/agent-id doctor
	cp "$$(lean --print-prefix)/LICENSE" .lake/release/LEAN-LICENSE
	cp "$$(lean --print-prefix)/LICENSES" .lake/release/LEAN-LICENSES
	tar czf .lake/release/webmcp-id-linux-x86_64.tar.gz --exclude=AGENTS.md README.md SECURITY.md LICENSE LICENSE-MIT CHANGELOG.md docs AgentId AgentId.lean Main.lean native Acceptance.lean Proofs.lean Makefile lean-toolchain lakefile.lean lake-manifest.json scripts/setup-lean.sh scripts/check-release.sh scripts/check-reconciliation.sh scripts/check-rotation.sh scripts/exercise.sh -C .lake/release agent-id LEAN-LICENSE LEAN-LICENSES
	cd .lake/release && sha256sum webmcp-id-linux-x86_64.tar.gz > SHA256SUMS
