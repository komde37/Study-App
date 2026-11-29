#!/usr/bin/env bash
# 수험 플래너를 Mac의 Xcode 또는 iOS 시뮬레이터에서 시연하기 위한 준비 스크립트예요.
#
#   ./ios/xcode_demo.sh        의존성을 준비하고 Xcode에서 프로젝트를 열어요.
#   ./ios/xcode_demo.sh sim    iOS 시뮬레이터를 켜고 앱을 바로 실행해요.
#
# 저장소 맨 위에서 실행하든 ios 폴더 안에서 실행하든 같아요.
#
# macOS 기본 bash(3.2)에서도 돌아가게 썼어요.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "$(uname)" != "Darwin" ]]; then
  echo "이 스크립트는 macOS에서만 실행할 수 있어요."
  exit 1
fi
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "Xcode가 필요해요. App Store에서 설치하고 한 번 실행해 주세요."
  exit 1
fi
if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter가 필요해요. 설치 안내: https://docs.flutter.dev/get-started/install/macos"
  exit 1
fi

echo "▶ $(flutter --version | head -1)"
echo "▶ $(xcodebuild -version | head -1)"

# 이 프로젝트는 CocoaPods 대신 Swift Package Manager로 플러그인을 붙여요.
flutter config --enable-swift-package-manager >/dev/null
# Xcode가 읽는 ios/Flutter/Generated.xcconfig 와 Swift 패키지(ios/Flutter/ephemeral)를 만들어요.
# 이 파일들은 컴퓨터마다 경로가 달라서 Git에 올리지 않아요.
flutter pub get
flutter precache --ios

if [[ "${1:-}" == "sim" ]]; then
  open -a Simulator
  echo "▶ 시뮬레이터가 켜지길 기다리는 중…"
  device=""
  for _ in $(seq 1 60); do
    device="$(xcrun simctl list devices booted | grep -m1 -oE '[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}' || true)"
    if [[ -n "$device" ]]; then
      break
    fi
    sleep 1
  done
  if [[ -z "$device" ]]; then
    echo "켜진 시뮬레이터를 찾지 못했어요. Simulator 앱에서 기기를 하나 켠 뒤 다시 실행해 주세요."
    exit 1
  fi
  flutter run -d "$device"
else
  open ios/Runner.xcworkspace
  echo "▶ Xcode가 열렸어요. Runner 타깃 → Signing & Capabilities에서 Team을 고른 뒤 ▶ Run을 누르세요."
fi
