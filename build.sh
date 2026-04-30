#!/bin/bash
# ============================================================
#  StreamGo Build & IPA Packaging Script
#  For TrollStore unsigned installation
#
#  Usage:
#    chmod +x build.sh
#    ./build.sh              # Build unsigned IPA
#    ./build.sh release      # Build Release config
#    ./build.sh debug        # Build Debug config
#    ./build.sh clean        # Clean build artifacts
#
#  Requirements:
#    - macOS with Xcode 14+ installed
#    - Xcode Command Line Tools (xcode-select --install)
# ============================================================

set -euo pipefail

# ── Configuration ──────────────────────────────────────
PROJECT_NAME="StreamGo"
BUNDLE_ID="com.streamgo.player"
TEAM_ID=""                    # Leave empty for unsigned build
PROVISIONING_PROFILE=""       # Leave empty for unsigned
CONFIGURATION="${1:-release}"
ARCHIVE_PATH="./build/${PROJECT_NAME}.xcarchive"
APP_PATH="./build/${PROJECT_NAME}.app"
IPA_PATH="./build/${PROJECT_NAME}.ipa"
PAYLOAD_PATH="./build/Payload"
SWIFT_VERSION="5.9"
MIN_IOS="14.0"
SCHEME="${PROJECT_NAME}"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
NC='\033[0m' # No Color

# ── Help ───────────────────────────────────────────────
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    echo -e "${PURPLE}StreamGo Build Script${NC}"
    echo ""
    echo "Usage: ./build.sh [release|debug|clean|setup]"
    echo ""
    echo "  release   Build Release configuration (default)"
    echo "  debug     Build Debug configuration"
    echo "  clean     Remove all build artifacts"
    echo "  setup     Generate Xcode project from source"
    echo ""
    echo "Output: build/${PROJECT_NAME}.ipa"
    exit 0
fi

# ── Clean ──────────────────────────────────────────────
if [[ "${1:-}" == "clean" ]]; then
    echo -e "${YELLOW}Cleaning build artifacts...${NC}"
    rm -rf ./build
    echo -e "${GREEN}Done.${NC}"
    exit 0
fi

# ── Setup: Generate Xcode Project ──────────────────────
if [[ "${1:-}" == "setup" ]]; then
    echo -e "${BLUE}Generating Xcode project...${NC}"
    bash ./generate_xcodeproj.sh
    echo -e "${GREEN}Xcode project generated.${NC}"
    echo ""
    echo "Open ${PROJECT_NAME}.xcodeproj in Xcode to build manually,"
    echo "or run: ./build.sh to build the IPA directly."
    exit 0
fi

# ── Validate Configuration ─────────────────────────────
case "$CONFIGURATION" in
    release|Release) CONFIGURATION="Release" ;;
    debug|Debug)     CONFIGURATION="Debug" ;;
    *)
        echo -e "${RED}Error: Unknown configuration '$CONFIGURATION'. Use 'release' or 'debug'.${NC}"
        exit 1
        ;;
esac

# ── Header ─────────────────────────────────────────────
echo ""
echo -e "${PURPLE}╔══════════════════════════════════════════╗${NC}"
echo -e "${PURPLE}║       StreamGo IPA Builder v2.0          ║${NC}"
echo -e "${PURPLE}║       TrollStore Unsigned Package        ║${NC}"
echo -e "${PURPLE}╚══════════════════════════════════════════╝${NC}"
echo ""
echo -e "Configuration: ${GREEN}${CONFIGURATION}${NC}"
echo -e "Deployment Target: ${GREEN}iOS ${MIN_IOS}+${NC}"
echo -e "Output: ${GREEN}${IPA_PATH}${NC}"
echo ""

# ── Step 1: Generate Xcode project if missing ──────────
if [[ ! -f "${PROJECT_NAME}.xcodeproj/project.pbxproj" ]]; then
    echo -e "${YELLOW}Xcode project not found. Generating...${NC}"
    bash ./generate_xcodeproj.sh
fi

# ── Step 2: Clean previous build ───────────────────────
echo -e "${BLUE}[1/5] Cleaning previous build...${NC}"
rm -rf ./build
mkdir -p ./build

# ── Step 3: xcodebuild archive ─────────────────────────
echo -e "${BLUE}[2/5] Building ${PROJECT_NAME} (${CONFIGURATION})...${NC}"

BUILD_CMD=(
    xcodebuild
    -project "${PROJECT_NAME}.xcodeproj"
    -scheme "${SCHEME}"
    -configuration "${CONFIGURATION}"
    -sdk iphoneos
    -derivedDataPath ./build/DerivedData
)

# Add code signing settings for unsigned build
if [[ -z "$TEAM_ID" ]]; then
    echo -e "${YELLOW}  → Building WITHOUT code signing (for TrollStore)${NC}"
    BUILD_CMD+=(
        CODE_SIGN_IDENTITY=""
        CODE_SIGNING_REQUIRED=NO
        CODE_SIGNING_ALLOWED=NO
        AD_HOC_CODE_SIGNING_ALLOWED=YES
    )
else
    BUILD_CMD+=(
        DEVELOPMENT_TEAM="${TEAM_ID}"
    )
fi

BUILD_CMD+=(
    build
)

if "${BUILD_CMD[@]}"; then
    echo -e "${GREEN}  ✓ Build succeeded${NC}"
else
    echo -e "${RED}  ✗ Build failed${NC}"
    echo ""
    echo -e "${YELLOW}Tip: Make sure you've generated the Xcode project first:${NC}"
    echo "  ./build.sh setup"
    exit 1
fi

# ── Step 4: Locate .app ────────────────────────────────
echo -e "${BLUE}[3/5] Locating .app bundle...${NC}"

# Find the built .app in DerivedData
APP_SOURCE=$(find ./build/DerivedData -name "${PROJECT_NAME}.app" -type d | head -1)

if [[ -z "$APP_SOURCE" ]]; then
    echo -e "${RED}  ✗ Could not find ${PROJECT_NAME}.app in build output.${NC}"
    echo ""
    echo -e "${YELLOW}Checking for .app in derived data structure...${NC}"
    find ./build/DerivedData -name "*.app" -type d
    exit 1
fi

echo -e "  Found: ${APP_SOURCE}"

# ── Step 5: Package into IPA ───────────────────────────
echo -e "${BLUE}[4/5] Packaging IPA...${NC}"

# Create Payload directory
mkdir -p "${PAYLOAD_PATH}"

# Copy .app into Payload
cp -R "${APP_SOURCE}" "${PAYLOAD_PATH}/"

# Create IPA (zip the Payload folder and rename to .ipa)
cd ./build
zip -rq "${PROJECT_NAME}.ipa" Payload
cd ..

echo -e "${GREEN}  ✓ IPA created${NC}"

# ── Step 6: Summary ────────────────────────────────────
echo -e "${BLUE}[5/5] Verifying...${NC}"

IPA_SIZE=$(du -sh "${IPA_PATH}" | cut -f1)
APP_NAME=$(plutil -p "${PAYLOAD_PATH}/${PROJECT_NAME}.app/Info.plist" 2>/dev/null | grep CFBundleDisplayName | cut -d'"' -f2 || echo "${PROJECT_NAME}")
APP_VERSION=$(plutil -p "${PAYLOAD_PATH}/${PROJECT_NAME}.app/Info.plist" 2>/dev/null | grep CFBundleShortVersionString | cut -d'"' -f4 || echo "2.0.0")
APP_BUNDLE=$(plutil -p "${PAYLOAD_PATH}/${PROJECT_NAME}.app/Info.plist" 2>/dev/null | grep CFBundleIdentifier | cut -d'"' -f4 || echo "${BUNDLE_ID}")

echo ""
echo -e "${GREEN}╔══════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║          Build Complete! ✓               ║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════╝${NC}"
echo ""
echo -e "  Product:    ${PURPLE}${APP_NAME}${NC}"
echo -e "  Version:    ${APP_VERSION}"
echo -e "  Bundle ID:  ${APP_BUNDLE}"
echo -e "  Size:       ${IPA_SIZE}"
echo -e "  Signed:     ${YELLOW}NO (Unsigned — ready for TrollStore)${NC}"
echo ""
echo -e "  IPA:        ${PURPLE}${IPA_PATH}${NC}"
echo ""
echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "  ${YELLOW}TrollStore Install Instructions:${NC}"
echo -e "  1. Transfer ${PROJECT_NAME}.ipa to your iPhone"
echo -e "     (AirDrop / File Sharing / Local WiFi)"
echo -e "  2. Open ${PURPLE}TrollStore${NC} (巨魔商店)"
echo -e "  3. Tap the + button and select the IPA"
echo -e "  4. The app will be permanently signed"
echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

# Optional: open build directory
if [[ "$(uname)" == "Darwin" ]]; then
    echo -e "${BLUE}Opening build folder...${NC}"
    open ./build
fi
