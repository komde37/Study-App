# Supabase 서버 (2차: 계정 동기화와 AI 이유 문구)

앱이 로그인했을 때만 쓰는 서버예요. 로그인하지 않으면 앱은 1차처럼 폰 안에서만 돌아가요.
건강 기록은 여기 오지 않아요.

| 파일 | 하는 일 |
| --- | --- |
| `migrations/20261205000000_sync_and_ai_quota.sql` | 동기화 표 4개(subjects, tasks, study_sessions, settings), 행 단위 보안(RLS), AI 하루 횟수 표(ai_usage)와 함수 |
| `migrations/20261206000000_moved_tasks_and_notes.sql` | 연기한 할 일의 처음 날(tasks.moved_from, 주간 기록 "수 → 목")과 빠른 기록 표(notes: 앱 일정 · 메모 · 생각 · 하루 회고) |
| `migrations/20261210000000_optional_category.sql` | 3차: 할 일과 타이머 기록의 분류(subject_id)를 비워도 돼요(범용 일정 앱) |
| `migrations/20261211000000_task_state.sql` | 3차: 할 일 상태(tasks.state: 'hold' 보류 · 'drop' 제외 · 'week' 이번 주 할 일, 하루 회고의 불렛저널 옮기기와 날을 정하지 않은 그 주의 일) |
| `migrations/20261212000000_week_review.sql` | 3차: 빠른 기록 종류에 주간 회고('weekReview', 한 주에 한 줄, day는 그 주 월요일) |
| `migrations/20261213000000_habits.sql` | 3차: 빠른 기록 종류에 습관('habit')과 습관을 한 날('habitCheck', 해빗 트래커) |
| `functions/now-reason/` | 홈의 "AI로 쓰기". 로그인 확인 → 하루 횟수 → Claude API(Claude Haiku 5.5) → 문장 검사 |
| `functions/delete-account/` | 계정 화면의 "계정 삭제". 부른 사람의 계정과 서버 기록을 지워요 |
| `tests/` | DB 규칙 테스트(Postgres로 돌려요) |

## 처음 한 번: 직접 해야 하는 설정

계정과 키는 본인 이름으로 만들어야 해서 아래는 직접 해야 해요. 명령은 저장소 맨 위 폴더에서 실행해요.
CLI는 Node.js가 있으면 `npx supabase`로 바로 쓸 수 있어요.

1. [Supabase](https://supabase.com/dashboard)에서 새 프로젝트를 만들어요. 무료 요금제는 일주일 동안 활동이 적으면
   프로젝트가 일시 중지돼요.
2. CLI로 로그인하고, 프로젝트를 연결하고, 표를 만들어요.

   ```bash
   npx supabase login
   npx supabase init                                # supabase/config.toml을 만들어요(처음 한 번)
   npx supabase link --project-ref <프로젝트 ref>    # 대시보드 주소 .../project/<ref>
   npx supabase db push                             # migrations/의 SQL을 올려요(새 파일이 생기면 다시 실행)
   ```

3. [Anthropic 콘솔](https://console.anthropic.com/)에서 API 키를 만들어 함수 비밀값으로 넣어요.
   키는 앱과 저장소에 넣지 않아요.

   ```bash
   npx supabase secrets set ANTHROPIC_API_KEY=<API 키>
   # 바꾸고 싶을 때만(기본값: 하루 3회, claude-haiku-5-5)
   npx supabase secrets set AI_DAILY_LIMIT=3 CLAUDE_MODEL=claude-haiku-5-5
   ```

   `CLAUDE_MODEL`을 바꾼다면 생각 끄기(`thinking: disabled`)를 받는 모델이어야 해요. Claude Haiku 5.5는 받아요.

4. 함수 두 개를 배포해요. 플랫폼의 JWT 확인(`verify_jwt`)은 기본값(켜짐) 그대로 둬요.

   ```bash
   npx supabase functions deploy now-reason
   npx supabase functions deploy delete-account
   ```

5. 대시보드의 [Email Templates](https://supabase.com/dashboard/project/_/auth/templates) 화면에서 **Magic link or OTP**
   템플릿과 **Confirm sign up** 템플릿 둘 다에 `{{ .Token }}`을 넣어요. 그래야 메일에 6자리 코드가 가요. 예:

   ```html
   <h2>일정 플래너 로그인 코드</h2>
   <p>앱에 이 코드를 입력하세요: {{ .Token }}</p>
   ```

6. 다른 사람도 로그인하게 하려면 메일 발송 서비스(SMTP)를 연결해요. Supabase 기본 메일은 프로젝트 팀원 주소로만
   보내고, 시간당 보내는 수도 제한돼요. 연결은 [SMTP 설정](https://supabase.com/dashboard/project/_/auth/smtp) 화면에서
   하고, 연결 직후에는 시간당 30통으로 제한되니 [Rate Limits](https://supabase.com/dashboard/project/_/auth/rate-limits)에서
   필요한 만큼 올려요.
7. 앱에 주소와 공개 키를 넣어 빌드해요. 대시보드 [Settings > API keys](https://supabase.com/dashboard/project/_/settings/api-keys)의
   publishable key(`sb_publishable_...`)를 써요. secret key는 절대 앱에 넣지 않아요.

   ```bash
   flutter run \
     --dart-define=SUPABASE_URL=https://<프로젝트 ref>.supabase.co \
     --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
   ```

   GitHub Actions가 만드는 APK에 넣으려면 저장소 **Settings > Secrets and variables > Actions** 에
   `SUPABASE_URL`과 `SUPABASE_PUBLISHABLE_KEY`를 넣어요. 없으면 계정·AI 기능이 꺼진 APK가 나와요.

## 함수가 주고받는 것

두 함수 모두 `POST`, `Authorization: Bearer <로그인 토큰>`만 받아요(앱은 `supabase.functions.invoke`로 불러요).
플랫폼의 `verify_jwt`는 공개 키만 보내도 통과시켜서, 함수 안에서 Supabase 로그인 서버에 토큰을 한 번 더 확인해요.

### now-reason

| 요청 본문 | 응답 |
| --- | --- |
| `{"status": true}` | `200 {"limit": 3, "remaining": 2}` (횟수를 쓰지 않아요) |
| `{"input": {...}}` 성공 | `200 {"reason": "…", "limit": 3, "remaining": 1}` |
| 값이 이상함 | `400 {"error": "bad_input", "field": "now"}` (횟수를 쓰지 않아요) |
| 로그인 안 함 | `401 {"error": "unauthorized"}` |
| 오늘 다 씀 | `429 {"error": "quota", "limit": 3, "remaining": 0}` |
| Claude 거절·오류·문장 검사 걸림 | `502 {"error": "refused" \| "failed" \| "unusable", ...}` (횟수를 돌려줘요) |

`input`의 모양은 `functions/now-reason/logic.ts`의 `ReasonInput`이에요. 지금 시각·요일, 지금 할 일(분류, 제목, 시작
시각), 분류별 오늘 집중한 분과 목표 분, 집중 시간대, 다가오는 날까지 남은 날, 다음 일정까지 남은 분만 받아요. 그 밖의 값은
버려서 Claude에 가지 않아요. 받은 문장이 60자를 넘거나 진단·질병·치료 같은 말이 있으면 쓰지 않아요.

### delete-account

`200 {"deleted": true}`. 토큰 주인의 계정만 지우고, 표의 줄은 `auth.users`를 따라 함께 지워져요. 폰의 기록은 앱이
그대로 둬요.

## 테스트

```bash
# 함수(Deno 2). Claude API와 Supabase는 부르지 않고 가짜로 확인해요.
deno test --allow-env supabase/functions

# DB 규칙. Postgres 관리자 계정으로 돌려요(psql 환경 변수 PGHOST, PGUSER, PGPASSWORD를 따라요).
supabase/tests/run_database_test.sh
```

DB 테스트는 실제 Supabase 대신 `tests/supabase_stub.sql`로 역할(anon, authenticated, service_role)과 `auth.uid()`를
흉내 내요. 확인하는 것: 더 오래된 고침은 받지 않기, 남의 줄 읽기·쓰기 막기, 지우기 막기, 폰에만 두는 설정 막기,
앱이 횟수 함수를 직접 못 부르기, 하루 3회, 계정 삭제 때 기록 지우기.
