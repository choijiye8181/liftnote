#!/bin/bash
# 가장 새 iOS의 아이폰 시뮬레이터를 켜고 그 번호를 적는다.
# 시험과 함께 켜면 느린 서버에서는 덜 켜진 채로 앱을 열다가 시간이 넘어 실패한다.
set -euo pipefail
ID=$(xcrun simctl list devices available -j | python3 -c "
import json, re, sys
devices = json.load(sys.stdin)['devices']
versions = sorted((k for k in devices if 'iOS' in k), key=lambda k: [int(n) for n in re.findall(r'\d+', k)], reverse=True)
print([d['udid'] for k in versions for d in devices[k] if d['name'].startswith('iPhone')][0])")
# 켜기가 가끔 끝나지 않는다. 12분이 지나면 끄고 다시 켠다.
for TRY in 1 2 3; do
    xcrun simctl boot "$ID" >&2 || true
    xcrun simctl bootstatus "$ID" -b >&2 &
    BOOT=$!
    for _ in $(seq 72); do kill -0 $BOOT 2>/dev/null || break; sleep 10; done
    if ! kill -0 $BOOT 2>/dev/null; then wait $BOOT && break || continue; fi
    echo "시뮬레이터가 켜지지 않아 다시 켬 ($TRY)" >&2
    kill -9 $BOOT || true
    killall -9 com.apple.CoreSimulator.CoreSimulatorService >&2 || true
    sleep 5
done
echo "$ID"
