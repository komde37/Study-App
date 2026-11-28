# 수험 플래너

수험생과 자격증 준비생을 위한 스케줄 앱이에요. 휴대폰 건강앱(안드로이드 Health Connect, iPhone Apple 건강)의 수면·운동 기록을 내 평소 기준과 비교해서, 오늘 공부량과 "지금 할 일"을 개인에게 맞춰 줘요.

- 앱: Flutter (안드로이드 먼저, iOS는 클라우드 Mac 빌드로 뒤따라감)
- 기획 문서: 수험생 스케줄 앱 프로젝트, 수험 플래너 개발 준비서 (Claude Docs)
- 디자인 시안: 수험 플래너 시안 캔버스의 "홈 (타일 시안)"

## 실행

```
flutter pub get
flutter run            # 연결된 안드로이드 폰이나 에뮬레이터에서 실행
flutter test           # 계산 로직과 홈 화면 테스트
flutter analyze        # 코드 검사
```

Windows 개발 환경 설치 순서는 개발 준비서의 "Windows 개발 환경 설치"를 보세요.

## 휴대폰에 바로 깔아 보기 (APK)

개발 환경 없이도 GitHub가 APK를 만들어 줘요.

1. 저장소의 Actions 탭에서 가장 최근 "Flutter 검사" 실행을 열어요.
2. 아래 Artifacts의 `study-planner-apk`를 내려받아 압축을 풀어요.
3. `app-release.apk`를 휴대폰으로 옮겨 열고, "출처를 알 수 없는 앱" 설치를 허용해요.

테스트용 서명이라 플레이 스토어에는 올릴 수 없어요.

## 건강앱 연결

- 안드로이드는 Health Connect에서 수면, 운동, 걸음, 심박 변이를 읽기만 해요. 안드로이드 14 이상은 기본으로 들어 있고, 9~13은 플레이 스토어에서 Health Connect 앱을 받아야 해요.
- 삼성 헬스를 쓰면 삼성 헬스 설정에서 Health Connect 동기화를 켜야 기록이 넘어와요.
- 처음 연결한 날에도 Health Connect가 지난 30일 기록을 보여 줘서 평소 기준을 바로 만들어요. 기록이 7일보다 적으면 "기준 만드는 중"이에요.
- iPhone(Apple 건강)은 iOS 빌드 단계에서 Xcode의 HealthKit 설정을 켜야 해요.
