#!/bin/sh
set -e

# 小旺数码 · 延迟升级 — Codemagic (macOS) 未签名 IPA 构建脚本
WORK="$(pwd)"
cd "$WORK"

if [ -z "${DEVELOPER_DIR:-}" ] || [ ! -x "$DEVELOPER_DIR/usr/bin/xcodebuild" ]; then
  for X in /Applications/Xcode*.app/Contents/Developer; do
    if [ -x "$X/usr/bin/xcodebuild" ]; then
      DEVELOPER_DIR="$X"
      export DEVELOPER_DIR
      break
    fi
  done
fi
if [ -n "${DEVELOPER_DIR:-}" ]; then
  PATH="$DEVELOPER_DIR/usr/bin:$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain/usr/bin:$PATH"
  export PATH
fi

echo "=== Xcode ==="
xcodebuild -version

if ! command -v ldid >/dev/null 2>&1; then
  echo "=== Installing ldid ==="
  brew install ldid
fi

echo "=== Build unsigned app ==="
xcodebuild \
  -project Regitela.xcodeproj \
  -target Regitela \
  -configuration Release \
  -sdk iphoneos \
  SYMROOT="$WORK/build" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  DEVELOPMENT_TEAM= \
  IPHONEOS_DEPLOYMENT_TARGET=15.0 \
  build

APP="$WORK/build/Release-iphoneos/Regitela.app"
test -d "$APP"

echo "=== Bundle built-in resources ==="
cp -a Regitela/Resources/. "$APP/"
ls -l "$APP"/XWDelay_*.mobileconfig

echo "=== Build root helper ==="
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=15.0 -O2 -Wall \
  -o "$APP/rgtroot" Helper/rgtroot.c
ls -l "$APP/rgtroot"

VERSION=$(grep -m1 'MARKETING_VERSION' Regitela.xcodeproj/project.pbxproj | sed -E 's/.*= *"?([^";]*)"?;.*/\1/')
echo "VERSION=$VERSION"

OUT="$WORK/output"
rm -rf "$OUT" "$WORK/Payload"
mkdir -p "$OUT"

echo "=== Package IPA (App Group entitlements) ==="
ldid -SRegitela/Regitela.entitlements "$APP/Regitela"
ldid -SRegitela/Regitela.entitlements "$APP/rgtroot"
ldid -e "$APP/Regitela"
mkdir -p "$WORK/Payload"
cp -a "$APP" "$WORK/Payload/"
zip -qry9 "$OUT/XWOTADelay_${VERSION}.ipa" Payload
rm -rf "$WORK/Payload"

echo "=== Package TIPA (TrollStore entitlements) ==="
ldid -SRegitela/TrollStore.entitlements "$APP/Regitela"
ldid -SRegitela/TrollStore.entitlements "$APP/rgtroot"
ldid -e "$APP/Regitela"
mkdir -p "$WORK/Payload"
cp -a "$APP" "$WORK/Payload/"
zip -qry9 "$OUT/XWOTADelay_${VERSION}.tipa" Payload
rm -rf "$WORK/Payload"

echo "=== Done ==="
ls -lh "$OUT"
unzip -l "$OUT/XWOTADelay_${VERSION}.ipa" | head -40
