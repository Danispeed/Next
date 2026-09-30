#!/bin/bash
# Build Next, sign it with a stable identity, install it to /Applications and launch it.
#
#   scripts/install.sh               build, install, launch
#   scripts/install.sh --build-only  build and sign into build/Next.app, nothing else
#
# Signing: macOS remembers Reminders access per code signature. An ad hoc
# signature changes on every build, so macOS would ask again after each rebuild.
# This script signs every build with the same certificate instead:
#   1. an "Apple Development" identity, if you have one (sign in to Xcode with an Apple ID), or
#   2. a self-signed "Next Local Signing" certificate, created on first run in its
#      own keychain file. Your login keychain and trust settings are not touched.
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="Next"
BUNDLE_ID="no.dathiaso.Next"
CONFIGURATION="Release"
DERIVED_DATA="build/DerivedData"
BUILT_APP="$DERIVED_DATA/Build/Products/$CONFIGURATION/$APP_NAME.app"
SIGNED_APP="build/$APP_NAME.app"
INSTALLED_APP="/Applications/$APP_NAME.app"
ENTITLEMENTS="Config/Next.entitlements"

SIGNING_NAME="Next Local Signing"
SIGNING_KEYCHAIN="${NEXT_SIGNING_KEYCHAIN:-$HOME/Library/Keychains/next-signing.keychain-db}"
# Protects only the self-signed certificate above, which is worth nothing outside this Mac.
SIGNING_KEYCHAIN_PASSWORD="next-local-signing"

build_only=false
if [[ "${1:-}" == "--build-only" ]]; then
    build_only=true
fi

step() {
    printf '\n==> %s\n' "$*"
}

create_signing_identity() {
    step "Creating signing certificate \"$SIGNING_NAME\" in $SIGNING_KEYCHAIN"
    local tmp
    tmp="$(mktemp -d)"
    trap 'rm -rf "$tmp"; trap - RETURN' RETURN

    /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
        -subj "/CN=$SIGNING_NAME" \
        -addext "basicConstraints=critical,CA:FALSE" \
        -addext "keyUsage=critical,digitalSignature" \
        -addext "extendedKeyUsage=critical,codeSigning" \
        -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null
    /usr/bin/openssl pkcs12 -export \
        -inkey "$tmp/key.pem" -in "$tmp/cert.pem" \
        -name "$SIGNING_NAME" -passout pass:next -out "$tmp/identity.p12"

    security create-keychain -p "$SIGNING_KEYCHAIN_PASSWORD" "$SIGNING_KEYCHAIN"
    security set-keychain-settings "$SIGNING_KEYCHAIN" # never auto-lock
    security unlock-keychain -p "$SIGNING_KEYCHAIN_PASSWORD" "$SIGNING_KEYCHAIN"
    security import "$tmp/identity.p12" -k "$SIGNING_KEYCHAIN" -P next -T /usr/bin/codesign >/dev/null
    # Lets codesign use the key without a password dialog.
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s \
        -k "$SIGNING_KEYCHAIN_PASSWORD" "$SIGNING_KEYCHAIN" >/dev/null
}

# Fills SIGN_ARGS with the codesign arguments for the chosen identity.
# NEXT_SELF_SIGNED=1 skips the Apple Development identity.
choose_signing_identity() {
    local apple_development=""
    if [[ "${NEXT_SELF_SIGNED:-0}" != 1 ]]; then
        apple_development="$(security find-identity -v -p codesigning 2>/dev/null \
            | awk '/"Apple Development/ { print $2; exit }')"
    fi
    if [[ -n "$apple_development" ]]; then
        echo "Signing with Apple Development identity $apple_development"
        SIGN_ARGS=(--sign "$apple_development")
        return
    fi

    if [[ ! -f "$SIGNING_KEYCHAIN" ]]; then
        create_signing_identity
    fi
    security unlock-keychain -p "$SIGNING_KEYCHAIN_PASSWORD" "$SIGNING_KEYCHAIN"
    if ! security find-identity -p codesigning "$SIGNING_KEYCHAIN" | grep -q "\"$SIGNING_NAME\""; then
        echo "error: $SIGNING_KEYCHAIN has no \"$SIGNING_NAME\" certificate." >&2
        echo "Remove it and run again: security delete-keychain \"$SIGNING_KEYCHAIN\"" >&2
        exit 1
    fi
    echo "Signing with \"$SIGNING_NAME\""
    SIGN_ARGS=(--keychain "$SIGNING_KEYCHAIN" --sign "$SIGNING_NAME")
}

step "Generating Xcode project"
xcodegen generate --quiet

step "Building ($CONFIGURATION)"
# The full log goes to a file: Xcode prints plug-in errors about simulators and
# devices when its first-launch components are out of date, which is noise for
# a Mac app. (`sudo xcodebuild -runFirstLaunch` silences them for good.)
BUILD_LOG="build/xcodebuild.log"
mkdir -p build
if ! xcodebuild \
    -project "$APP_NAME.xcodeproj" \
    -scheme "$APP_NAME" \
    -configuration "$CONFIGURATION" \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$DERIVED_DATA" \
    build >"$BUILD_LOG" 2>&1; then
    grep -E ' error: |BUILD FAILED' "$BUILD_LOG" >&2 || tail -40 "$BUILD_LOG" >&2
    echo "Build failed. Full log: $BUILD_LOG" >&2
    exit 1
fi
grep -E '\.swift:[0-9]+:[0-9]+: warning: ' "$BUILD_LOG" | sort -u || true
echo "Build succeeded"

step "Signing"
choose_signing_identity
rm -rf "$SIGNED_APP"
ditto "$BUILT_APP" "$SIGNED_APP"
codesign --force --timestamp=none --entitlements "$ENTITLEMENTS" "${SIGN_ARGS[@]}" "$SIGNED_APP"
codesign --verify --strict "$SIGNED_APP"
codesign --display --requirements - "$SIGNED_APP" 2>&1 | sed -n 's/^designated => /Designated requirement: /p'

if $build_only; then
    echo
    echo "Built $SIGNED_APP"
    exit 0
fi

step "Installing to $INSTALLED_APP"
if [[ -d "$INSTALLED_APP" ]]; then
    installed_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$INSTALLED_APP/Contents/Info.plist" 2>/dev/null || true)"
    if [[ "$installed_id" != "$BUNDLE_ID" ]]; then
        echo "error: $INSTALLED_APP exists but is not Next ($installed_id). Not touching it." >&2
        exit 1
    fi
fi

if pgrep -xq "$APP_NAME"; then
    echo "Quitting running $APP_NAME"
    pkill -x "$APP_NAME" || true
    for _ in {1..50}; do
        pgrep -xq "$APP_NAME" || break
        sleep 0.1
    done
fi

rm -rf "$INSTALLED_APP"
ditto "$SIGNED_APP" "$INSTALLED_APP"

step "Launching"
open "$INSTALLED_APP"
echo "Done."
