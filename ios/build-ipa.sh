#!/bin/bash
set -euo pipefail

IOS_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$IOS_DIR/NCRBillionaire/NCRBillionaire.xcodeproj"
SCHEME="NCRBillionaire"
: "${DEVELOPMENT_TEAM:?Set DEVELOPMENT_TEAM to your Apple Developer Team ID}"
: "${NCR_API_BASE_URL:?Set NCR_API_BASE_URL to the deployed HTTPS API origin}"
case "$NCR_API_BASE_URL" in https://* ) ;; * ) echo "NCR_API_BASE_URL must use HTTPS." >&2; exit 2;; esac
case "$NCR_API_BASE_URL" in *.invalid* ) echo "Replace the placeholder API host before building." >&2; exit 2;; esac

xcodebuild -version >/dev/null
BUILD_DIR="$IOS_DIR/build"
mkdir -p "$BUILD_DIR"
xcodebuild -resolvePackageDependencies -project "$PROJECT" -scheme "$SCHEME" \
  NCR_API_BASE_URL="$NCR_API_BASE_URL"
xcodebuild -project "$PROJECT" -scheme "$SCHEME" -configuration Release -sdk iphoneos \
  -archivePath "$BUILD_DIR/NCRBillionaire.xcarchive" archive \
  DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" NCR_API_BASE_URL="$NCR_API_BASE_URL" \
  -allowProvisioningUpdates

EXPORT_METHOD="${EXPORT_METHOD:-development}"
python3 - "$BUILD_DIR/ExportOptions.plist" "$DEVELOPMENT_TEAM" "$EXPORT_METHOD" <<'PY'
import plistlib, sys
path, team, method = sys.argv[1:]
with open(path, "wb") as stream:
    plistlib.dump({"method": method, "signingStyle": "automatic", "teamID": team,
                   "destination": "export", "stripSwiftSymbols": True,
                   "thinning": "<none>"}, stream)
PY
xcodebuild -exportArchive -archivePath "$BUILD_DIR/NCRBillionaire.xcarchive" \
  -exportPath "$BUILD_DIR/export" -exportOptionsPlist "$BUILD_DIR/ExportOptions.plist" \
  -allowProvisioningUpdates
echo "IPA exported to $BUILD_DIR/export/"
