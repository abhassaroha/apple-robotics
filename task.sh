#!/usr/bin/env zsh
set -euo pipefail

WORKSPACE="AppleRobotics.xcworkspace"
BUILD_DIR="./build_catalyst"
RECEIVER_APP="${BUILD_DIR}/Build/Products/Debug-maccatalyst/Receiver.app"
TRANSMITTER_APP="${BUILD_DIR}/Build/Products/Debug-maccatalyst/Transmitter.app"
XCODEGEN_BIN="${XCODEGEN:-$HOME/.local/src/XcodeGen/.build/release/xcodegen}"

usage() {
    echo "Usage: ./task.sh <command>"
    echo ""
    echo "Mac (Mac Catalyst) commands:"
    echo "  run-receiver          (or run-receiver-mac)    - Build & launch Receiver on Mac"
    echo "  run-transmitter       (or run-transmitter-mac) - Build & launch Transmitter on Mac"
    echo "  run-all                                        - Build & launch both Receiver & Transmitter on Mac"
    echo "  build-receiver-mac                             - Build Receiver for Mac"
    echo "  build-transmitter-mac                          - Build Transmitter for Mac"
    echo ""
    echo "Connected Device (iPhone/iPad) commands:"
    echo "  run-receiver-device   (or deploy-receiver-device)    - Build, install & launch Receiver on iPhone"
    echo "  run-transmitter-device (or deploy-transmitter-device) - Build, install & launch Transmitter on iPhone"
    echo "  build-receiver-ios                                   - Build Receiver for iOS device"
    echo "  build-transmitter-ios                                - Build Transmitter for iOS device"
    echo ""
    echo "General commands:"
    echo "  test                  - Run Shared package unit tests"
    echo "  regen                 - Regenerate .xcodeproj files with XcodeGen"
    echo "  clean                 - Clean build artifacts"
}

case "${1:-help}" in
    run-receiver|run-receiver-mac)
        echo "==> Building Receiver for Mac Catalyst..."
        xcodebuild -workspace "$WORKSPACE" \
            -scheme Receiver \
            -destination 'platform=macOS,variant=Mac Catalyst' \
            -derivedDataPath "$BUILD_DIR" \
            CODE_SIGN_IDENTITY="-" \
            CODE_SIGNING_REQUIRED=NO \
            build
        echo "==> Launching Receiver..."
        open "$RECEIVER_APP"
        ;;
    run-transmitter|run-transmitter-mac)
        echo "==> Building Transmitter for Mac Catalyst..."
        xcodebuild -workspace "$WORKSPACE" \
            -scheme Transmitter \
            -destination 'platform=macOS,variant=Mac Catalyst' \
            -derivedDataPath "$BUILD_DIR" \
            CODE_SIGN_IDENTITY="-" \
            CODE_SIGNING_REQUIRED=NO \
            build
        echo "==> Launching Transmitter..."
        open "$TRANSMITTER_APP"
        ;;
    run-all)
        "$0" run-receiver
        "$0" run-transmitter
        ;;
    build-receiver-mac)
        echo "==> Building Receiver for Mac Catalyst..."
        xcodebuild -workspace "$WORKSPACE" \
            -scheme Receiver \
            -destination 'platform=macOS,variant=Mac Catalyst' \
            -derivedDataPath "$BUILD_DIR" \
            CODE_SIGN_IDENTITY="-" \
            CODE_SIGNING_REQUIRED=NO \
            build
        ;;
    build-transmitter-mac)
        echo "==> Building Transmitter for Mac Catalyst..."
        xcodebuild -workspace "$WORKSPACE" \
            -scheme Transmitter \
            -destination 'platform=macOS,variant=Mac Catalyst' \
            -derivedDataPath "$BUILD_DIR" \
            CODE_SIGN_IDENTITY="-" \
            CODE_SIGNING_REQUIRED=NO \
            build
        ;;
    build-receiver-ios)
        echo "==> Building Receiver for iOS..."
        xcodebuild -workspace "$WORKSPACE" \
            -scheme Receiver \
            -destination 'generic/platform=iOS' \
            CODE_SIGNING_ALLOWED=NO \
            build
        ;;
    run-receiver-device|deploy-receiver-device|run-receiver-ios)
        echo "==> Building and deploying Receiver to connected device..."
        DEVICE_ID=$(xcrun devicectl list devices 2>/dev/null | grep -E 'available \(paired\)' | awk '{print $3}' | head -n 1)
        if [ -z "$DEVICE_ID" ]; then
            echo "Error: No paired/available iOS device found."
            exit 1
        fi
        echo "==> Detected device: $DEVICE_ID"
        xcodebuild -workspace "$WORKSPACE" \
            -scheme Receiver \
            -destination "generic/platform=iOS" \
            -derivedDataPath ./build_device \
            DEVELOPMENT_TEAM="7P73XJ9SWP" \
            build
        xcrun devicectl device install app --device "$DEVICE_ID" ./build_device/Build/Products/Debug-iphoneos/Receiver.app
        xcrun devicectl device process launch --device "$DEVICE_ID" com.appleRobotics.receiver
        ;;
    build-transmitter-ios)
        echo "==> Building Transmitter for iOS..."
        xcodebuild -workspace "$WORKSPACE" \
            -scheme Transmitter \
            -destination 'generic/platform=iOS' \
            CODE_SIGNING_ALLOWED=NO \
            build
        ;;
    run-transmitter-device|deploy-transmitter-device|run-transmitter-ios)
        echo "==> Building and deploying Transmitter to connected device..."
        DEVICE_ID=$(xcrun devicectl list devices 2>/dev/null | grep -E 'available \(paired\)' | awk '{print $3}' | head -n 1)
        if [ -z "$DEVICE_ID" ]; then
            echo "Error: No paired/available iOS device found."
            exit 1
        fi
        echo "==> Detected device: $DEVICE_ID"
        xcodebuild -workspace "$WORKSPACE" \
            -scheme Transmitter \
            -destination "generic/platform=iOS" \
            -derivedDataPath ./build_device \
            DEVELOPMENT_TEAM="7P73XJ9SWP" \
            build
        xcrun devicectl device install app --device "$DEVICE_ID" ./build_device/Build/Products/Debug-iphoneos/Transmitter.app
        xcrun devicectl device process launch --device "$DEVICE_ID" com.appleRobotics.transmitter
        ;;
    test)
        echo "==> Running Shared package tests..."
        swift test --package-path Shared
        ;;
    regen)
        echo "==> Regenerating projects with XcodeGen..."
        "$XCODEGEN_BIN" generate --spec Transmitter/project.yml
        "$XCODEGEN_BIN" generate --spec Receiver/project.yml
        ;;
    clean)
        echo "==> Cleaning build artifacts..."
        rm -rf "$BUILD_DIR" ./build ./build_mac
        ;;
    help|--help|-h)
        usage
        ;;
    *)
        echo "Unknown command: $1"
        usage
        exit 1
        ;;
esac
