#!/bin/bash
# 가장 새 iOS의 아이폰 시뮬레이터를 켜고 그 번호를 적는다.
# 시험과 함께 켜면 느린 서버에서는 덜 켜진 채로 앱을 열다가 시간이 넘어 실패한다.
set -euo pipefail
ID=$(xcrun simctl list devices available -j | python3 -c "
import json, re, sys
devices = json.load(sys.stdin)['devices']
versions = sorted((k for k in devices if 'iOS' in k), key=lambda k: [int(n) for n in re.findall(r'\d+', k)], reverse=True)
print([d['udid'] for k in versions for d in devices[k] if d['name'].startswith('iPhone')][0])")
xcrun simctl boot "$ID" >&2
xcrun simctl bootstatus "$ID" -b >&2
echo "$ID"
