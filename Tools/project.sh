#!/bin/bash
# 기구 그림을 받고 Xcode 프로젝트를 만든다. 빌드 서버에서 쓴다.
# Homebrew로 설치하면 인텔 Mac에서는 XcodeGen을 처음부터 만드느라 5~8분이 걸려, 공식 완성본을 받아 내용이 같은지 확인하고 쓴다.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=2.49.1
SUM=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
DIR=$(mktemp -d)
curl -fsSL --retry 5 --retry-all-errors "https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip" -o "$DIR/xcodegen.zip"
echo "$SUM  $DIR/xcodegen.zip" | shasum -a 256 -c -
unzip -q "$DIR/xcodegen.zip" -d "$DIR"
Tools/equipment.sh
"$DIR/xcodegen/bin/xcodegen" generate
