#!/bin/bash
# 릴리스 빌드 → ~/Applications/비서.app 으로 묶고 같은 인증서로 서명한다 (재빌드해도 macOS 권한 유지).
set -euo pipefail
cd "$(dirname "$0")"
IDENTITY="$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')"
[ -n "$IDENTITY" ] || { echo "Apple Development 서명 인증서가 없어요"; exit 1; }
APP="$HOME/Applications/비서.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Biseo"

pkill -x Biseo 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp "$BIN" "$APP/Contents/MacOS/Biseo"
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify "$APP"
echo "빌드 완료: $APP"
