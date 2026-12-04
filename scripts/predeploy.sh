#!/bin/sh
# 배포 전 게이트 — 여기서 실패하면 DeployBar 가 아카이브를 만들지 않는다.
#
# 단위 테스트(LectureQTests)를 먼저 돌리고, Release 빌드가 되는지 본다.
# LectureQ.xcodeproj 는 커밋하지 않으므로(.gitignore) project.yml 에서 먼저 만든다.
#
# ⚠️ CODE_SIGNING_ALLOWED=NO 로 빠르게 만들지 말 것 — entitlements(샌드박스)가 빠진 빌드는 배포 경로를 대변하지 못한다.
set -e
# DeployBar 가 돌릴 때는 로그인 셸 PATH 가 없어 Homebrew 도구(xcodegen)를 못 찾는다.
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$ROOT"

xcodegen generate >/dev/null

# Xcode 계정 로그인이 풀려 있어도 서명되게 App Store Connect API 키로 인증한다
# (DeployBar 아카이브와 같은 키 — fastlane-shared/asc.env). 키가 없으면 Xcode 계정에 맡긴다.
AUTH=""
ASC_ENV="$HOME/Documents/workspace/fastlane-shared/asc.env"
if [ -f "$ASC_ENV" ]; then
  . "$ASC_ENV"
  KEY="$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
  [ -f "$KEY" ] || KEY="$(eval echo "${ASC_KEY_PATH:-}")"
  if [ -n "$ASC_KEY_ID" ] && [ -n "$ASC_ISSUER_ID" ] && [ -f "$KEY" ]; then
    AUTH="-authenticationKeyPath $KEY -authenticationKeyID $ASC_KEY_ID -authenticationKeyIssuerID $ASC_ISSUER_ID"
  fi
fi

echo "🧪 단위 테스트 (LectureQTests)"
xcodebuild test \
  -project LectureQ.xcodeproj \
  -scheme LectureQ \
  -destination 'platform=macOS' \
  -allowProvisioningUpdates $AUTH \
  -quiet

echo "🔨 Release 빌드 (LectureQ)"
xcodebuild build \
  -project LectureQ.xcodeproj \
  -scheme LectureQ \
  -configuration Release \
  -destination 'platform=macOS' \
  -allowProvisioningUpdates $AUTH \
  -quiet

echo ""
echo "✅ 게이트 통과 — 배포 가능"
