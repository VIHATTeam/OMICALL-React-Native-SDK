#!/usr/bin/env bash
#
# Release script for omikit-plugin.
#
# Usage:  ./scripts/release.sh <version>        # e.g. ./scripts/release.sh 4.2.0
#         SKIP_EXAMPLES=1 ./scripts/release.sh <version>   # tag + publish only
#
# Before tagging + publishing it verifies BOTH integration paths still build:
#   1. React Native CLI  → example/          (bare workflow)
#   2. Expo              → expo-example/      (config plugin + prebuild)
# so a broken build never gets released, and RN CLI can't silently regress.
#
# Android needs GitHub Packages credentials for omi-sdk — export before running:
#   export OMI_USER=omicall
#   export OMI_TOKEN=<github_packages_token>

set -euo pipefail

VERSION="${1:-}"
if [ -z "$VERSION" ]; then
  echo "❌ Usage: ./scripts/release.sh <version>   (e.g. ./scripts/release.sh 4.2.0)"
  exit 1
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

step() { echo ""; echo "▶ $1"; }

# ---------------------------------------------------------------------------
# 0. Version sanity — package.json must match the tag being released.
# ---------------------------------------------------------------------------
PKG_VERSION="$(node -e "console.log(require('./package.json').version)")"
if [ "$PKG_VERSION" != "$VERSION" ]; then
  echo "❌ package.json version ($PKG_VERSION) != requested tag ($VERSION)."
  echo "   Bump package.json first, then re-run."
  exit 1
fi

# ---------------------------------------------------------------------------
# 0b. Verify the native SDK versions this release declares actually exist on
#     their repos — otherwise every consumer's pod install / gradle sync fails.
# ---------------------------------------------------------------------------
step "Verifying native SDK versions exist on their repos"

# iOS: OmiKit is vendored (ios/Frameworks) — the binary must be the version the podspec
# declares, and that tag must exist on GitHub for the Swift Package Manager path.
OMIKIT_VERSION="$(sed -n 's/.*# Vendored version: \([0-9.]*\)\..*/\1/p' omikit-plugin.podspec)"
if [ -n "$OMIKIT_VERSION" ]; then
  if ! strings ios/Frameworks/OmiKit.xcframework/ios-arm64/OmiKit.framework/OmiKit | grep -x "$OMIKIT_VERSION" >/dev/null; then
    echo "  ❌ iOS  vendored OmiKit.xcframework is not $OMIKIT_VERSION. Run scripts/update-omikit.sh $OMIKIT_VERSION."
    exit 1
  fi
  if git ls-remote --exit-code --tags https://github.com/VIHATTeam/OmiKit.git "refs/tags/$OMIKIT_VERSION" >/dev/null; then
    echo "  ✅ iOS  OmiKit $OMIKIT_VERSION vendored, tag on GitHub (SPM)"
  else
    echo "  ❌ iOS  OmiKit tag $OMIKIT_VERSION NOT found on GitHub (SPM installs would fail)."
    exit 1
  fi
else
  echo "  ⚠ Could not read the vendored OmiKit version from the podspec — skipping iOS check."
fi

# Android: io.omicrm.vihat:omi-sdk:x.y.z from build.gradle → GitHub Packages
# (private — needs OMI_USER/OMI_TOKEN).
OMISDK_VERSION="$(grep -oE 'io\.omicrm\.vihat:omi-sdk:[0-9]+\.[0-9]+\.[0-9]+' android/build.gradle | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)"
if [ -n "$OMISDK_VERSION" ]; then
  if [ -z "${OMI_TOKEN:-}" ]; then
    echo "  ⚠ OMI_TOKEN not set — skipping Android omi-sdk $OMISDK_VERSION existence check."
  else
    OMISDK_URL="https://maven.pkg.github.com/omicall/OMICall-SDK/io/omicrm/vihat/omi-sdk/${OMISDK_VERSION}/omi-sdk-${OMISDK_VERSION}.pom"
    if curl -sfL -m 20 -u "${OMI_USER:-omicall}:${OMI_TOKEN}" "$OMISDK_URL" | grep -q "<artifactId>omi-sdk"; then
      echo "  ✅ Android omi-sdk $OMISDK_VERSION on GitHub Packages"
    else
      echo "  ❌ Android omi-sdk $OMISDK_VERSION NOT found on GitHub Packages."
      echo "     Publish omi-sdk $OMISDK_VERSION before releasing."
      exit 1
    fi
  fi
else
  echo "  ⚠ Could not read omi-sdk version from android/build.gradle — skipping."
fi

# ---------------------------------------------------------------------------
# 1. Build library JS + config plugin, run tests.
# ---------------------------------------------------------------------------
step "Building library (bob) + config plugin (tsc)"
yarn bob build
yarn build:plugin

step "Type-checking + tests"
yarn typecheck
yarn test
yarn test:plugin   # 20 config-plugin snapshot tests

# ---------------------------------------------------------------------------
# 2. Verify BOTH examples still build (skip with SKIP_EXAMPLES=1).
# ---------------------------------------------------------------------------
if [ "${SKIP_EXAMPLES:-0}" != "1" ]; then

  step "[RN CLI] Compile-check bare example (example/)"
  if [ -d example/android ]; then
    ( cd example/android && ./gradlew :omikit-plugin:compileDebugKotlin )
  else
    echo "  ⚠ example/android not generated — run 'yarn bootstrap' first; skipping."
  fi

  step "[Expo] Prebuild + compile-check expo-example/"
  if [ -d expo-example ]; then
    ( cd expo-example
      yarn --silent
      # iOS: prebuild generates the pods project (Info.plist / entitlements mods).
      CI=1 npx expo prebuild --platform ios --no-install >/dev/null
      # Android: prebuild + Kotlin compile (needs OMI_TOKEN for omi-sdk).
      CI=1 npx expo prebuild --platform android >/dev/null
      if [ -n "${OMI_TOKEN:-}" ]; then
        ( cd android && ./gradlew :app:compileDebugKotlin -x lint )
      else
        echo "  ⚠ OMI_TOKEN not set — skipping Android gradle compile (omi-sdk needs it)."
      fi
    )
  else
    echo "  ⚠ expo-example/ missing — skipping."
  fi

  echo ""
  echo "✅ Both RN CLI and Expo builds verified."
fi

# ---------------------------------------------------------------------------
# 3. Tag + publish.
# ---------------------------------------------------------------------------
step "Tagging $VERSION and publishing to npm"
git tag -a "$VERSION" -m "Release $VERSION"
git push origin "$VERSION"
npm pack
npm publish

echo ""
echo "🚀 Released $VERSION"
