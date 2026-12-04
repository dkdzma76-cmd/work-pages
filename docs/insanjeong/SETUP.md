# 인산정진로상담부 — 서버 연결·배포 안내 (1~3단계 전체)

처음 한 번 약 40~60분. 비용: Supabase 무료 요금제로 시작할 수 있고, AI 기능(글쓰기 도우미·피드백 초안)은 Anthropic API 사용량만큼 요금이 듭니다(확인 필요: 요금제·정책은 바뀔 수 있어요).

## 묶음 구성

| 파일 | 설명 |
|---|---|
| `index.html` | 앱 본체(파일 1개). 위쪽 `CONFIG` 두 줄만 채우면 됩니다 |
| `supabase/schema.sql` | 1단계 데이터 표·보안 규칙 (상담, 수업, 과제) |
| `supabase/schema_v2.sql` | 2·3단계 데이터 표·보안 규칙 (글쓰기 오류노트, 3칸 피드백, 갤러리, 포트폴리오, 설정) |
| `supabase/functions/ai/index.ts` | AI 서버 함수 (글 교정, 피드백 초안) |
| `supabase/provision.mjs` | 교사·학생 162명 계정을 한 번에 만드는 스크립트 |

> AI 기능이 필요 없다면 5단계(AI 함수)는 건너뛰어도 됩니다. 나머지 기능은 모두 동작하고, 글쓰기 도우미·AI 초안 버튼만 "아직 준비되지 않았어요"라고 알려 줘요.

## 1단계 · Supabase 프로젝트 만들기

1. https://supabase.com 에서 가입 → **New project**
2. **Region은 Northeast Asia (Seoul)** 을 고르세요.
3. Database password는 안전한 곳에 적어 두세요.

## 2단계 · 보안 설정 (중요)

1. **Authentication → Sign In / Providers → Email**
   - **"Allow new users to sign up" 끄기** ← 외부인이 마음대로 가입하지 못하게 합니다.

## 3단계 · 데이터베이스 만들기

**SQL Editor → New query** 에서 **순서대로** 각각 붙여 넣고 **Run**:

1. `supabase/schema.sql`
2. `supabase/schema_v2.sql`
3. `supabase/sql/insanjeong/schema_grants.sql` (로그인 사용자에게 표 접근 권한 부여. 빠지면 "permission denied for table" 오류)

둘 다 여러 번 실행해도 안전합니다. (v2를 안 돌리면 앱은 동작하지만 2·3단계 화면에 "schema_v2.sql을 실행하세요" 안내가 보입니다.)

## 4단계 · 계정 만들기

컴퓨터에 Node.js 18 이상이 필요합니다.

1. Supabase **Project Settings → API** 에서 `Project URL`과 **비밀 키**를 복사합니다.
   - 비밀 키 = `service_role`(예전 이름) 또는 `secret key`(새 이름, `sb_secret_…`). **공개 키(anon/publishable)가 아닙니다.**
2. `supabase` 폴더에서 터미널을 열고:

```bash
npm install @supabase/supabase-js
# Mac/Linux
SUPABASE_URL="https://xxxx.supabase.co" SUPABASE_SERVICE_ROLE_KEY="(비밀 키)" node provision.mjs
# Windows PowerShell
$env:SUPABASE_URL="https://xxxx.supabase.co"; $env:SUPABASE_SERVICE_ROLE_KEY="(비밀 키)"; node provision.mjs
```

3. 같은 폴더에 `passwords.csv` 가 생깁니다(학번·이름·초기 비밀번호). 교사 아이디는 `teacher` 입니다.
   - 학생 이름을 넣으려면 실행 전에 `roster.csv`(`30101,홍길동` 형식)를 같은 폴더에 두세요.
4. 비밀번호는 학생에게 **개별로** 전달하고 파일을 지우세요. 학생은 앱의 **내정보**에서 비밀번호를 바꿀 수 있어요.
5. 비밀번호를 잊은 학생: `node provision.mjs --reset 30101`

⚠ 비밀 키는 모든 보안 규칙을 건너뛰는 열쇠입니다. `index.html`에 넣거나 메신저로 보내지 마세요. 작업 후 Supabase에서 재발급(rotate)하는 것을 권합니다.

## 5단계 · AI 기능 켜기 (선택)

1. https://console.anthropic.com 에서 API 키를 만듭니다. 사용 한도(월 예산)를 꼭 설정하세요.
2. Supabase CLI 설치 후(https://supabase.com/docs/guides/cli) 터미널에서:

```bash
supabase login
supabase link --project-ref (프로젝트 참조 ID)
supabase secrets set ANTHROPIC_API_KEY=sk-ant-여기에키
supabase functions deploy ai --no-verify-jwt
```

- `--no-verify-jwt`: 함수 안에서 로그인한 사용자인지 직접 확인합니다(공개 키만으로는 호출할 수 없어요).
- 모델을 바꾸려면 `supabase secrets set AI_MODEL=모델이름` (기본값은 `index.ts`의 `DEFAULT_MODEL`). **모델 이름이 지금도 유효한지 Anthropic 문서에서 확인하세요.**
- 하루 사용 한도(학생 20회, 교사 300회)는 `index.ts` 위쪽 `LIMITS`에서 바꿀 수 있어요. 바꾼 뒤에는 다시 deploy 하세요.

## 6단계 · 앱에 연결하기

`index.html`을 메모장으로 열어 위쪽 두 줄을 채웁니다.

```js
var CONFIG={
  SUPABASE_URL:'https://xxxx.supabase.co',
  SUPABASE_ANON_KEY:'(anon 또는 publishable 공개 키)'
};
```

공개 키는 웹페이지에 들어가도 괜찮은 키입니다. 데이터는 `schema.sql`·`schema_v2.sql`의 보안 규칙(RLS)이 지킵니다.

## 7단계 · 배포하기

1. https://app.netlify.com/drop 에 `index.html` 파일을 끌어다 놓기 (또는 GitHub Pages 등 정적 파일 호스팅)
2. 생성된 주소를 학생에게 안내. 휴대폰에서 **홈 화면에 추가**하면 앱처럼 쓸 수 있어요.

## 교사 첫 사용

1. `teacher` 로 로그인 → **내정보**에서 비밀번호 변경
2. **진로상담 → 달력·일정 → ⏰ 교시 시각 설정**에서 학교 시간표에 맞게 교시별 시작 시각 입력
3. **진로수업 → 수업 자료 등록** (숙제를 쓰면 과제가 자동 생성되고, 과제 주제는 갤러리 분류에 쓰여요)

## 점검 목록

- [ ] 학생 계정으로 로그인 → 상담 신청 → 교사 계정에서 승인
- [ ] 두 학생이 같은 시간에 신청하면 한 명은 "방금 다른 학생이 예약했어요" 안내
- [ ] 학생 A 화면에 학생 B의 상담·제출물이 보이지 않음
- [ ] 학생 계정에서 교사 메모가 보이지 않음
- [ ] 사진 올리기(과제) 후 교사 화면에서 파일 열림
- [ ] 글쓰기 도우미: 글을 넣고 [다듬기 시작] → 제안이 나오고, 수락 후 [수정본 적용]이 됨
- [ ] 교사: 학생 제출물에서 [AI 초안 만들기] → 3칸이 채워지고 [피드백 보내기] 후 학생 화면에 보임
- [ ] 우수작 추천 → 학생이 [공개해도 좋아요] 누르기 전에는 다른 학생 갤러리에 보이지 않음
- [ ] 학생이 제출 글을 고쳐 다시 제출하면 공개가 멈추고 다시 동의를 받음
- [ ] 갤러리 → 모음집 만들기 → 인쇄 창에서 "PDF로 저장"

## 알아 둘 점

- **갤러리는 글(텍스트)만** 보여 줍니다. 사진·파일은 제출한 학생과 교사만 열 수 있어요.
- **갤러리 공개 전에 교사가 글을 읽고 추천**하세요. 글 속 개인정보(전화번호, 주소 등)가 없는지 확인이 필요해요.
- **문장 교정의 규범 근거(rule)** 는 AI가 알려 주는 참고 정보라 "확인 필요"로 표시됩니다. 최종 기준은 국립국어원 한국어 어문 규범(https://korean.go.kr/kornorms/main/main.do)이에요.
- 사전 버튼은 단어를 복사하고 표준국어대사전·우리말샘 첫 화면을 엽니다. 거기서 붙여 넣어 검색하세요. (우리말샘은 일반인이 편찬에 참여하는 사전이라 표준어 여부는 표준국어대사전으로 확인하세요.)
- 푸시 알림은 없습니다. 앱을 열면 홈 화면에서 오늘·내일 상담을 알려 줘요.

## 운영 전 확인할 일 (학교와 협의)

- 학생 개인정보(학번·이름·상담 내용·제출물)를 수집·보관하고, **글이 AI 서비스(Anthropic, 해외 업체)로 전송**됩니다. 학교 개인정보 보호 담당자와 먼저 협의하고, 개인정보 국외 이전 고지·동의 여부는 **확인 필요**합니다. AI 기능을 쓰지 않으려면 5단계를 하지 않으면 됩니다.
- 보관·파기: 학년 종료 시 Supabase **Table Editor**에서 `bookings`, `chat_messages`, `submissions`, `error_notes`, `portfolio_notes`, `gallery_posts`를 비우고 **Storage → submissions** 폴더도 삭제하세요.
- 무료 요금제는 오랫동안 접속이 없으면 프로젝트가 일시 중지될 수 있습니다(확인 필요).
