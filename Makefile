.PHONY: test build dmg install

ROOT := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
SCHEME := SayItFlow
DEST ?= /Applications/SayItFlow.app

ifeq ($(UNSIGNED),1)
SIGNING_FLAGS := CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO
endif

test:
	cd "$(ROOT)apps/macos" && xcodebuild test \
		-scheme $(SCHEME) \
		-destination 'platform=macOS,arch=arm64' \
		$(SIGNING_FLAGS)

build:
	@if ! xcodebuild -version >/dev/null 2>&1; then \
		echo "ERROR: Full Xcode required."; exit 1; \
	fi
	cd "$(ROOT)apps/macos" && xcodebuild \
		-scheme $(SCHEME) \
		-configuration Debug \
		-destination 'platform=macOS,arch=arm64' \
		$(SIGNING_FLAGS) \
		build

dmg:
	"$(ROOT)scripts/make-dmg.sh"

install: dmg
	@pkill -x SayItFlow 2>/dev/null || true
	@sleep 1
	@set -euo pipefail; \
	trap 'hdiutil detach /tmp/sayitflow-dmg >/dev/null 2>&1 || true' EXIT; \
	hdiutil attach "$(ROOT)build/SayItFlow.dmg" -nobrowse -mountpoint /tmp/sayitflow-dmg && \
	rm -rf "$(DEST)" && \
	ditto /tmp/sayitflow-dmg/SayItFlow.app "$(DEST)" && \
	echo "Installed $(DEST)"
