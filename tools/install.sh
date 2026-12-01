#!/bin/bash
# Builds Camel Drop and installs it on an iPhone connected to this Mac.
# Works with a free Apple ID (no developer program); such installs expire after 7 days,
# so run this again to renew.
#
# Usage: tools/install.sh            # the only connected iPhone
#        tools/install.sh <UDID>     # a specific one, when several are connected
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT/CamelDrop/CamelDrop.xcodeproj"
LOCAL_SIGNING="$ROOT/CamelDrop/Signing.local.xcconfig"
DERIVED="$ROOT/build/DerivedData"

if ! grep -Eq '^[[:space:]]*DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*[A-Z0-9]{10}' "$LOCAL_SIGNING" 2>/dev/null \
   || grep -q 'ABCDE12345' "$LOCAL_SIGNING"; then
    echo "서명 설정이 없습니다."
    echo "  CamelDrop/Signing.local.xcconfig.example 을 Signing.local.xcconfig 로 복사하고"
    echo "  DEVELOPMENT_TEAM 과 PRODUCT_BUNDLE_IDENTIFIER 를 채워 주세요. (README '내 폰에 설치하기' 참고)"
    exit 1
fi

# Find a connected physical iPhone.
UDID="${1:-}"
if [ -z "$UDID" ]; then
    JSON="$(mktemp)"
    trap 'rm -f "$JSON"' EXIT
    xcrun devicectl list devices --json-output "$JSON" >/dev/null
    DEVICES="$(python3 -I - "$JSON" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
for d in data.get("result", {}).get("devices", []):
    hw = d.get("hardwareProperties", {})
    conn = d.get("connectionProperties", {})
    if hw.get("reality") == "physical" and hw.get("platform") == "iOS" \
            and conn.get("pairingState") == "paired":
        print(hw.get("udid", ""), d.get("deviceProperties", {}).get("name", "iPhone"), sep="\t")
PY
)"
    COUNT="$(printf '%s' "$DEVICES" | grep -c . || true)"
    if [ "$COUNT" -eq 0 ]; then
        echo "연결된 iPhone을 찾지 못했습니다. 케이블로 연결하고, 폰에서 '이 컴퓨터를 신뢰'를 누른 뒤 다시 실행하세요."
        exit 1
    elif [ "$COUNT" -gt 1 ]; then
        echo "iPhone이 여러 대 연결되어 있습니다. 설치할 기기의 UDID를 붙여서 실행하세요:"
        printf '%s\n' "$DEVICES" | sed 's/^/  tools\/install.sh /'
        exit 1
    fi
    UDID="$(printf '%s' "$DEVICES" | cut -f1)"
    echo "설치할 기기: $(printf '%s' "$DEVICES" | cut -f2) ($UDID)"
fi

echo "빌드 중… (처음에는 몇 분 걸립니다)"
xcodebuild -project "$PROJECT" -scheme CamelDrop -configuration Release \
    -destination "id=$UDID" -derivedDataPath "$DERIVED" \
    -allowProvisioningUpdates -quiet build

APP="$DERIVED/Build/Products/Release-iphoneos/CamelDrop.app"
echo "설치 중…"
xcrun devicectl device install app --device "$UDID" "$APP"

echo "완료! 폰에서 Camel Drop을 실행하세요. 7일 뒤 앱이 열리지 않으면 이 스크립트를 다시 실행하면 됩니다."
