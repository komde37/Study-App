# 일정 플래너 · iOS (Xcode)

이 폴더가 일정 플래너의 iOS 앱(Xcode 프로젝트)이에요. 화면과 기능 코드(Dart)는 저장소 맨 위의 [`lib/`](../lib)에 있고, 안드로이드 앱(`android/`)과 같은 코드예요. 이 폴더에는 iOS에만 필요한 설정이 들어 있어요.

> 폴더 이름과 위치(`ios/`)는 바꾸면 안 돼요. Flutter가 이 경로를 Xcode 프로젝트로 찾아요.

## 들어 있는 것

| 파일 | 내용 |
| --- | --- |
| `Runner.xcworkspace` | Xcode에서 여는 파일 |
| `Runner.xcodeproj` | 프로젝트 설정: 번들 ID `kr.komde.studyPlanner`, 최소 iOS 15.0, 권한 파일 연결(Debug·Release·Profile) |
| `Runner/Info.plist` | 앱 이름 "일정 플래너", 건강·캘린더 사용 이유 문구, 백그라운드 작업 이름, iPhone 세로 고정 |
| `Runner/Runner.entitlements` | HealthKit(Apple 건강 읽기) 권한 |
| `Runner/AppDelegate.swift` | 알림, 백그라운드 일정 확인 등록, 앱 데이터 iCloud 백업 제외 |
| `Runner/SceneDelegate.swift` | Flutter 기본 화면 시작 코드(UIScene) |
| `Runner/Assets.xcassets` | 앱 아이콘(지금은 Flutter 기본 아이콘)과 실행 화면 |
| `Flutter/` | Flutter 빌드 설정(xcconfig) |
| `xcode_demo.sh` | Mac에서 시연을 준비하는 스크립트 |

## Xcode에서 시연하기 (Mac)

준비물: Mac, [Xcode](https://apps.apple.com/app/xcode/id497799835)(설치 후 한 번 실행), [Flutter](https://docs.flutter.dev/get-started/install/macos) 3.50.1. iPhone에서 돌리려면 Apple ID도 필요해요.

1. 저장소의 `iOS` 브랜치를 받아요. Xcode 프로젝트(`ios/`)는 이 브랜치에만 있어요(`main`은 두 OS 공통 부분만).
   ```
   git clone -b iOS https://github.com/komde37/Study-App.git schedule-planner
   cd schedule-planner
   ```
   git 없이 받으려면 [iOS 브랜치 ZIP](https://github.com/komde37/Study-App/archive/refs/heads/iOS.zip)을 받아 풀고, 그 폴더에서 아래 스크립트를 `bash ios/xcode_demo.sh`로 실행해요.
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
- **번들 ID 오류:** `kr.komde.studyPlanner`가 이미 쓰인다는 오류가 나면 Signing & Capabilities에서 번들 ID 뒤에 내 이름을 붙여 바꿔요. 그럴 땐 `Info.plist`의 백그라운드 작업 이름은 그대로 둬도 돼요(번들 ID와 따로예요).
- **HealthKit 서명 오류:** Apple 계정 종류에 따라 HealthKit 서명 오류가 날 수 있어요. 그럴 땐 Signing & Capabilities에서 HealthKit 항목을 지우고 실행하세요. 그러면 건강 값은 읽지 못하고, 할 일·캘린더·타이머·목표는 건강 연결 없이 써요.
- **iPhone 실기기:** iPhone의 설정 → 개인정보 보호 및 보안 → 개발자 모드를 켜야 해요. 무료 Apple ID로 설치했다면 설정 → 일반 → VPN 및 기기 관리에서 내 개발자 인증서를 신뢰해야 열려요.

## iOS에만 있는 설정

- **백그라운드 일정 확인:** 앱 새로 고침 작업(BGAppRefreshTask) `kr.komde.studyPlanner.schedule-check`. 앱이 켜질 때 `AppDelegate`가 등록하고, 앱 안에서 "30분 뒤부터 돌려도 돼요"라고 예약해요. 실제로 언제 돌지는 iOS가 사용 습관을 보고 정해서, 앱을 자주 열지 않으면 드물게 돌아요. 일정 확인은 앱을 열 때마다 따로 해요.
  - Xcode에서 바로 시험하려면: 앱을 실행하고 홈 화면으로 나간 뒤 Xcode의 일시 정지(⏸)를 누르고, 아래 콘솔(lldb)에
    `e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"kr.komde.studyPlanner.schedule-check"]`
    를 입력한 다음 계속(▶)을 눌러요.
- **iCloud 백업 제외:** 건강 기록 요약이 든 데이터베이스(앱의 Documents 폴더)는 iCloud 백업에 넣지 않아요. 안드로이드의 백업 끔과 같은 뜻이에요.
- **세로 고정:** iPhone은 세로로만 써요(정사각형 타일을 세로 화면에 맞췄어요). iPad는 iPadOS 멀티태스킹 규칙 때문에 모든 방향을 그대로 두었어요.

## 시연 순서 예시

1. 앱을 열면 타일이 위에서부터 차례로 떠오르고, 주간 링·컨디션 점수·건강 막대가 차올라요.
2. "지금 할 일" 타일 오른쪽 아래 링(숫자 0·1이 피어오르는 버튼)을 눌러요. 시작·완료·미루기 세 버튼으로 쪼개져요. "완료"를 누르면 다음 할 일로 넘어가요.
3. 화면을 좌우로 밀거나, 아래 유리 탭 바를 좌우로 끌어 탭을 옮겨요. 캡슐이 늘어났다 줄며 따라와요.
4. 목표 탭에서 위로 밀어요. 큰 제목이 위쪽 유리 막대로 접히고, 끝에서는 고무줄처럼 튕겨요.
5. 홈의 "+"를 눌러요. 뒤 화면이 작아지며 시트가 올라와요.
6. 홈의 "오늘 일정" 제목을 눌러요. iOS 액션 시트(따로 떨어진 "취소")로 과목을 골라 그 과목 할 일만 봐요.
7. 타이머 탭에서 과목을 눌러요. 위 칸이 화면 폭 시계로 커지고, 시계는 바뀐 자리만 굴러가요.

## 확인된 것과 아직인 것

- 확인: 같은 Dart 코드의 검사(`flutter analyze` 경고 0건)와 테스트 208개 통과(iOS 모양으로 도는 테스트 포함: iOS 액션 시트, 고무줄 스크롤, iPhone SE·393×852·iPad 크기에서 전부 눌러 보기, 동작 줄이기). `Info.plist`와 권한 파일 형식 검사, Xcode 프로젝트 설정 세 곳의 권한 파일 연결.
- 아직: Mac에서의 실제 빌드·실행. 이 프로젝트는 리눅스에서 만들어서 Xcode를 돌려 보지 못했어요. 특히 `AppDelegate.swift`의 백그라운드 작업 등록 코드(`import workmanager_apple`)는 Xcode에서 처음 컴파일돼요. 오류가 나면 메시지를 그대로 알려 주세요.
