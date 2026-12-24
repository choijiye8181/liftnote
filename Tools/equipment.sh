#!/bin/bash
# 기구 그림을 RepDB의 공식 저장소에서 App/Equipment로 받는다. 빌드하기 전에 실행한다.
# 라이선스가 앱 안에서 쓰는 것만 허락하고 다시 배포하는 것은 막으므로 이 공개 저장소에는 그림을 넣지 않는다.
set -euo pipefail
cd "$(dirname "$0")/.."
BASE=https://raw.githubusercontent.com/RepDB/exercise-dataset/240f80216db18050f19d9cd8402ca126476d2b96/images/equipment
rm -rf App/Equipment && mkdir -p App/Equipment
# 앱의 목록에 있는 그림만 받는다.
KEYS=$(sed -nE 's/^ *\("([a-z-]+)", ".*/\1/p' App/EquipmentIcon.swift)
for KEY in $KEYS; do
  curl -fsSL --retry 5 --retry-all-errors "$BASE/$KEY.webp" -o "App/Equipment/equipment-$KEY.webp"
done
echo "기구 그림 $(ls App/Equipment | wc -l | tr -d ' ')개"
