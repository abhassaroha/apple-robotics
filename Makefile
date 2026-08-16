WORKSPACE = AppleRobotics.xcworkspace
XCODEGEN ?= $(shell which xcodegen 2>/dev/null || echo "$$HOME/.local/src/XcodeGen/.build/release/xcodegen")
BUILD_DIR = ./build_catalyst
RECEIVER_APP = $(BUILD_DIR)/Build/Products/Debug-maccatalyst/Receiver.app
TRANSMITTER_APP = $(BUILD_DIR)/Build/Products/Debug-maccatalyst/Transmitter.app

.PHONY: help regen test build-all build-receiver-mac run-receiver build-transmitter-mac run-transmitter run-all build-receiver-ios build-transmitter-ios clean

help:
	@echo "Available commands:"
	@echo "  make run-receiver          - Build and launch Receiver on Mac (Catalyst)"
	@echo "  make run-transmitter       - Build and launch Transmitter on Mac (Catalyst)"
	@echo "  make run-all               - Build and launch both Receiver & Transmitter"
	@echo "  make build-receiver-mac    - Build Receiver for Mac Catalyst"
	@echo "  make build-transmitter-mac - Build Transmitter for Mac Catalyst"
	@echo "  make build-receiver-ios    - Build Receiver for iOS device"
	@echo "  make build-transmitter-ios - Build Transmitter for iOS device"
	@echo "  make test                  - Run Shared package unit tests"
	@echo "  make regen                 - Regenerate .xcodeproj files via XcodeGen"
	@echo "  make clean                 - Remove build artifacts"

regen:
	@echo "==> Regenerating Xcode projects..."
	$(XCODEGEN) generate --spec Transmitter/project.yml
	$(XCODEGEN) generate --spec Receiver/project.yml

test:
	@echo "==> Running Shared package tests..."
	swift test --package-path Shared

build-receiver-mac:
	@echo "==> Building Receiver (Mac Catalyst)..."
	xcodebuild -workspace $(WORKSPACE) \
		-scheme Receiver \
		-destination 'platform=macOS,variant=Mac Catalyst' \
		-derivedDataPath $(BUILD_DIR) \
		CODE_SIGN_IDENTITY="-" \
		CODE_SIGNING_REQUIRED=NO \
		build

run-receiver: build-receiver-mac
	@echo "==> Launching Receiver..."
	open $(RECEIVER_APP)

build-transmitter-mac:
	@echo "==> Building Transmitter (Mac Catalyst)..."
	xcodebuild -workspace $(WORKSPACE) \
		-scheme Transmitter \
		-destination 'platform=macOS,variant=Mac Catalyst' \
		-derivedDataPath $(BUILD_DIR) \
		CODE_SIGN_IDENTITY="-" \
		CODE_SIGNING_REQUIRED=NO \
		build

run-transmitter: build-transmitter-mac
	@echo "==> Launching Transmitter..."
	open $(TRANSMITTER_APP)

run-all: run-receiver run-transmitter

build-receiver-ios:
	@echo "==> Building Receiver (iOS)..."
	xcodebuild -workspace $(WORKSPACE) \
		-scheme Receiver \
		-destination 'generic/platform=iOS' \
		CODE_SIGNING_ALLOWED=NO \
		build

build-transmitter-ios:
	@echo "==> Building Transmitter (iOS)..."
	xcodebuild -workspace $(WORKSPACE) \
		-scheme Transmitter \
		-destination 'generic/platform=iOS' \
		CODE_SIGNING_ALLOWED=NO \
		build

build-all: build-receiver-mac build-transmitter-mac build-receiver-ios build-transmitter-ios test

clean:
	@echo "==> Cleaning build artifacts..."
	rm -rf $(BUILD_DIR) ./build ./build_mac
