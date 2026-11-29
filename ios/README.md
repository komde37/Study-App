# 수험 플래너 · iOS (Xcode)

이 폴더가 수험 플래너의 iOS 앱(Xcode 프로젝트)이에요. 화면과 기능 코드(Dart)는 저장소 맨 위의 [`lib/`](../lib)에 있고 안드로이드와 함께 써요. 이 폴더에는 iOS에만 필요한 설정이 들어 있어요.

> 폴더 이름과 위치(`ios/`)는 바꾸면 안 돼요. Flutter가 이 경로를 Xcode 프로젝트로 찾아요.

## 들어 있는 것

| 파일 | 내용 |
| --- | --- |
| `Runner.xcworkspace` | Xcode에서 여는 파일 |
| `Runner.xcodeproj` | 프로젝트 설정: 번들 ID `com.example.suheomPlanner`, 최소 iOS 15.0 |
| `Runner/Info.plist` | 앱 이름 "수험 플래너", 건강 앱 사용 이유 문구 |
| `Runner/Runner.entitlements` | HealthKit(건강 앱 읽기) 권한 |
| `Runner/AppDelegate.swift`, `Runner/SceneDelegate.swift` | Flutter 기본 앱 시작 코드 |
| `Runner/Assets.xcassets` | 앱 아이콘(지금은 Flutter 기본 아이콘)과 실행 화면 |
| `Flutter/` | Flutter 빌드 설정(xcconfig) |
| `xcode_demo.sh` | Mac에서 시연을 준비하는 스크립트 |

## Xcode에서 시연하기 (Mac)

준비물: Mac, [Xcode](https://apps.apple.com/app/xcode/id497799835)(설치 후 한 번 실행), [Flutter](https://docs.flutter.dev/get-started/install/macos). iPhone에서 돌리려면 Apple ID도 필요해요.

1. 저장소를 받아요.
   ```
   git clone https://github.com/komde37/-.git suheom-planner
   cd suheom-planner
   git checkout claude/keen-archimedes-yi7mt8
   ```
2. 시연 스크립트를 실행해요. 의존성을 준비하고 Xcode에서 `ios/Runner.xcworkspace`를 열어요.
   ```
   ./ios/xcode_demo.sh
   ```
3. Xcode 왼쪽에서 **Runner** → **Signing & Capabilities** → **Team**에서 내 Apple ID를 골라요.
4. 위쪽 기기 목록에서 iPhone 시뮬레이터나 연결한 iPhone을 고르고 ▶ Run을 눌러요.

Xcode 없이 시뮬레이터에서 바로 보고 싶으면 `./ios/xcode_demo.sh sim`을 실행해요.

## 처음 열 때 알아 둘 것

- **스크립트를 먼저 실행해요.** 받자마자 `Runner.xcworkspace`를 열면 설정 파일(`Flutter/Generated.xcconfig`)이 없다는 오류가 나요. 이 파일과 플러그인 Swift 패키지(`Flutter/ephemeral/`)는 Mac마다 경로가 달라서 Git에 올리지 않고, 스크립트가 실행하는 `flutter pub get`으로 만들어져요.
- **CocoaPods는 필요 없어요.** 플러그인은 Swift Package Manager로 붙어요(`pod install` 안 함).
- **번들 ID 오류:** `com.example.suheomPlanner`가 이미 쓰인다는 오류가 나면 Signing & Capabilities에서 번들 ID 뒤에 내 이름을 붙여 바꿔요.
- **HealthKit 서명 오류:** Apple 계정 종류에 따라 HealthKit 서명 오류가 날 수 있어요. 그럴 땐 Signing & Capabilities에서 HealthKit 항목을 지우고 실행하세요. 건강 값은 예시로 보여요.
- **iPhone 실기기:** iPhone의 설정 → 개인정보 보호 및 보안 → 개발자 모드를 켜야 해요. 무료 Apple ID로 설치했다면 설정 → 일반 → VPN 및 기기 관리에서 내 개발자 인증서를 신뢰해야 열려요.

## 시연 순서 예시

1. 앱을 열면 타일이 순서대로 떠오르고, 링·막대가 차올라요.
2. "지금 할 일" 타일의 링(숫자가 피어오르는 버튼)을 눌러요. 세 버튼으로 쪼개져요. "완료"를 누르면 다음 할 일로 넘어가요.
3. 화면을 좌우로 밀거나, 아래 유리 탭바의 캡슐을 끌어 탭을 옮겨요.
4. 목표 탭에서 아래로 스크롤해요. 큰 제목이 위쪽 막대로 접혀요.
5. 홈의 "+"를 눌러요. 뒤 화면이 작아지며 시트가 올라와요.
6. 할 일을 길게 눌러요. iOS 액션 시트가 올라와요.
7. 타이머 탭에서 과목을 고르고 시작해요. 숫자가 굴러가고 버튼이 둘로 나뉘어요.

## 확인된 것과 아직인 것

- 확인: `Info.plist`와 권한 파일 형식, Xcode 프로젝트 파일 구조, 최소 iOS 15.0, 같은 코드로 만든 안드로이드 빌드와 테스트 45개.
- 아직: Mac에서의 실제 빌드·실행. 이 프로젝트는 리눅스에서 만들어서 Xcode를 돌려 보지 못했어요. 처음 실행할 때 오류가 나면 메시지를 그대로 알려 주세요.
