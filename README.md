# 수험 플래너

수험생과 자격증 준비생을 위한 스케줄 앱이에요. 휴대폰 건강앱(안드로이드 Health Connect, iPhone Apple 건강)의 수면·운동 기록을 내 평소 기준과 비교해서, 오늘 공부량과 "지금 할 일"을 개인에게 맞춰 줘요.

- 앱: Flutter 3.50.1 (안드로이드와 iOS, 한 코드)
- 기획 문서: 수험생 스케줄 앱 프로젝트, 수험 플래너 개발 준비서 (Claude Docs)
- 디자인 시안: 수험 플래너 시안 캔버스의 "홈 (타일 시안, 건강 개인화)"

<img src="docs/motion/home.png" width="300" alt="홈 화면">

## 지금 상태

개발 준비서 **1단계(뼈대와 홈 화면)**, **2단계(건강 데이터 연동, 실기기 확인 전)**, **3단계 중 계산 코드**, **4단계(할 일·과목·타이머·D-day 기기 저장)** 까지 들어 있어요.

| 들어 있는 것 | 아직 없는 것 |
| --- | --- |
| 홈: 날짜·D-day, 주간 달성 링, 컨디션·지금 할 일·오늘 일정·집중 시간대 타일, 제어센터식 건강 모듈 | 건강앱 값과 화면 값이 같은지 실제 폰(iPhone 1대, 안드로이드 1대)으로 확인 |
| 기기 저장(SQLite, drift): 과목, 할 일, 집중 기록, 시험일·목표 | 캘린더 연동과 알림(5단계). "알바 18–22시"는 예시 일정 |
| 할 일 추가(+)·체크·삭제(길게 누르기 → 액션 시트), 지금 할 일 시작·완료·미루기(30분) | 캘린더 탭 화면(지금은 안내 화면) |
| 집중 타이머: 끝내면 기록 저장 → 주간 링·집중 시간대·지금 할 일에 반영 | 타이머는 앱이 켜져 있는 동안만 재요 |
| 목표 탭: 시험일, 하루 목표, 과목별 목표, 예시 데이터 지우기 | 개인정보처리방침 화면 |
| 건강 탭: Health Connect·HealthKit에서 수면·운동·걸음·HRV 읽기(읽기 전용) | 스토어 출시용 서명 키와 패키지 이름 |

처음 실행하면 과목 4개, 오늘 예시 할 일 7개, 지난 2주 예시 집중 기록이 들어가요. 직접 쓰기 시작할 때 목표 탭의 "예시 데이터 지우기"로 지우면 돼요. 과목과 직접 넣은 기록은 남아요.

## 움직임

iOS의 움직임 원칙과, 사용자가 제공한 ZEN.COM 앱 화면 녹화에서 관찰한 움직임을 합쳤어요. 시간과 곡선은 `lib/design/motion.dart` 한 곳에서 정해요. 기기에서 "동작 줄이기"를 켜면 애니메이션이 꺼져요.

| ZEN.COM 녹화에서 본 움직임 → 우리 앱 | iOS의 움직임 → 우리 앱 |
| --- | --- |
| 링 버튼 위로 0·1이 계속 피어오름 → "지금 할 일" 타일의 링 | 물리 스프링(중간에 다시 눌러도 속도를 이어받음) → 모든 타일 누름 |
| 링이 겹친 원 세 개로 쪼개져 벌어지고 아이콘 → 라벨 순서(약 0.73초) → 시작·완료·미루기 | 끝에서 고무줄처럼 늘어나는 스크롤 |
| 손가락을 따라 좌우로 넘어가는 페이지 → 탭 사이 스와이프 | 큰 제목 → 틴트 유리 상단 막대의 작은 제목 |
| | 시트가 올라오면 뒤 화면이 작아지며 물러남, 액션 시트, 알림창 |
| | 진한 틴트 유리 탭바: 캡슐이 페이지를 따라가며 칸 사이에서 늘어남, 끌어서 이동, 햅틱 |
| | 숫자가 흐려졌다 또렷해지며 굴러가는 전환, 연속 곡률 모서리 |

| ZEN.COM 녹화(위)와 우리 앱(아래), 같은 시각 |
| --- |
| <img src="docs/motion/zen_vs_ours.png" width="760" alt="ZEN.COM 녹화와 우리 앱의 쪼개짐 비교"> |

| 첫 등장 | 링 쪼개짐 | 스와이프·탭 이동 | 시트 깊이감 |
| --- | --- | --- | --- |
| <img src="docs/motion/motion_1_entrance.gif" width="180"> | <img src="docs/motion/motion_2_zen_split.gif" width="180"> | <img src="docs/motion/motion_3_swipe_and_tab.gif" width="180"> | <img src="docs/motion/motion_4_sheet_depth.gif" width="180"> |

GIF는 테스트 환경에서 프레임을 찍어 만든 것이라, 실제 기기(초당 60~120프레임)보다 끊겨 보여요.

## Xcode에서 시연하기 (Mac)

iOS에 필요한 파일(Xcode 프로젝트, 권한 파일, 시연 스크립트)은 모두 [`ios/`](ios/) 폴더에 있어요. 자세한 내용은 [ios/README.md](ios/README.md)를 보세요.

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
   번들 ID(`com.example.suheomPlanner`)가 이미 쓰인다는 오류가 나면 뒤에 내 이름을 붙여 바꿔요.
4. 위쪽 기기 목록에서 iPhone 시뮬레이터나 연결한 iPhone을 고르고 ▶ Run을 눌러요.

Xcode 없이 시뮬레이터에서 바로 보고 싶으면 `./ios/xcode_demo.sh sim`을 실행해요.

- 플러그인은 CocoaPods 대신 Swift Package Manager로 붙어요. `pod install`은 필요 없어요.
- 건강 앱(HealthKit) 권한 파일은 `ios/Runner/Runner.entitlements`예요. Apple 계정 종류에 따라 HealthKit 서명 오류가 나면, Signing & Capabilities에서 HealthKit 항목을 지우고 실행하세요. 그러면 건강 값은 예시로 보여요.
- 이 저장소의 iOS 설정은 리눅스에서 만들고 파일 형식까지만 확인했어요. Mac에서의 실제 빌드는 아직 확인 전이에요.

시연 순서 예시:

1. 앱을 열면 타일이 순서대로 떠오르고, 링·막대가 차올라요.
2. "지금 할 일" 타일의 링(숫자가 피어오르는 버튼)을 눌러요. 세 버튼으로 쪼개져요. "완료"를 누르면 다음 할 일로 넘어가요.
3. 화면을 좌우로 밀거나, 아래 유리 탭바의 캡슐을 끌어 탭을 옮겨요.
4. 목표 탭에서 아래로 스크롤해요. 큰 제목이 위쪽 막대로 접혀요.
5. 홈의 "+"를 눌러요. 뒤 화면이 작아지며 시트가 올라와요.
6. 할 일을 길게 눌러요. iOS 액션 시트가 올라와요.
7. 타이머 탭에서 과목을 고르고 시작해요. 숫자가 굴러가고 버튼이 둘로 나뉘어요.

## 안드로이드에서 실행

```
flutter build apk --release --split-per-abi   # build/app/outputs/flutter-apk/
```

- 최소 안드로이드 8.0(API 26). 건강앱 연결은 안드로이드 9 이상에서 돼요. 대부분의 폰은 `app-arm64-v8a-release.apk`를 쓰면 돼요.
- 삼성 헬스를 쓰면 삼성 헬스 설정에서 Health Connect 동기화를 켜야 값이 들어와요.
- 릴리스 APK는 아직 Flutter 기본 디버그 키로 서명돼요.
- 글꼴(Noto Sans KR, Space Grotesk)은 처음 켤 때 인터넷으로 한 번 받아요. 인터넷이 없으면 기기 기본 글꼴로 보여요.

Windows 개발 환경 설치 순서는 개발 준비서의 "Windows 개발 환경 설치"를 보세요.

## 개발

```
flutter pub get
dart run build_runner build   # DB 코드(app_database.g.dart)를 다시 만들 때만
flutter test                  # 테스트 45개
flutter analyze               # 코드 검사
```

컨디션 점수는 개발 준비서 초안 그대로예요. 항목별 평소 대비 비율이 1.0이면 70점이고, 비율이 0.1 오를 때마다 10점씩 오르며 0~100에서 멈춰요. 가중치는 수면 0.5, 회복 0.3, 활동 0.2이고, 워치가 없으면 수면 0.7, 활동 0.3이에요. 기록이 7일보다 적으면 "기준 만드는 중"을 보여 줘요.

주간 링과 과목 진행은 타이머 기록으로 계산해요. 건강앱 값은 수면은 깬 날, 운동은 시작한 날, HRV는 그날 평균으로 묶고, 걸음은 지난날도 같은 시각까지만 세서 비교해요(`lib/domain/health_summary.dart`).

## 폴더 구조

```
lib/
  app/            앱 테마, 탭 페이지(좌우 스와이프), 틴트 유리 탭바
  data/           기기 DB(drift), 첫 실행 예시 데이터, PlannerController, 건강앱 연결
  design/         디자인 토큰, 진행 링, 움직임(motion.dart)
  domain/         평소 기준, 컨디션 점수, 집중 시간대, 지금 할 일, 진행률, 날짜 계산
  features/home   홈 화면, 할 일 추가 시트, 건강 예시 값
  features/timer  집중 타이머
  features/goal   시험일·목표 설정
  features/health 건강앱 연결 화면
ios/              iOS 전용: Xcode 프로젝트(Runner.xcworkspace), HealthKit 권한 파일,
                  시연 스크립트(xcode_demo.sh), iOS 안내(README.md)
docs/motion/      움직임 GIF와 ZEN.COM 비교 이미지
test/             계산·DB·화면 흐름 테스트
```
