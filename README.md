# 개인화된 스터디 플래너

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
