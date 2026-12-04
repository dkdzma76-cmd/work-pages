# 인산정진로상담부 — Claude Code 인계 문서

이 폴더를 컴퓨터에 풀고, 터미널에서 이 폴더로 이동해 `claude`를 실행한 뒤 아래 "붙여넣을 프롬프트"를 그대로 붙여 넣으세요.

## 1. 프로젝트 요약
- 고등학교 3학년 9개 반 × 18명(총 162명)용 모바일 진로수업·상담 웹앱. 교사 1명.
- 기능: 상담 신청·일정 조정·앱 내 채팅 상담(대면/온라인), 수업자료·과제 업로드, 글쓰기 도우미(맞춤법·띄어쓰기·비문·문체·간결화, 학생이 수락/거절), 오류노트·퀴즈, 교사 3칸 피드백(+AI 초안), 우수 보고서 갤러리(학생 동의 시에만 공개, 스탬프만, 댓글 없음, 월별 PDF), 포트폴리오, 진로탐색 링크.
- 개인정보 최소화: 실명 대신 학번(예: 30101). 로그인 이메일은 `<학번 소문자>@insanjeong.example.com`, 교사 아이디는 `teacher`.
- 시간표: 월 1~7(월 1교시는 회의라 제외), 화~목 1~7, 금 1~6. 상담 50분.

## 2. 파일
| 파일 | 설명 |
|---|---|
| `index.html` | 앱 본체(단일 파일). 맨 위 `CONFIG`의 `SUPABASE_URL`, `SUPABASE_ANON_KEY`가 **비어 있음** |
| `supabase/schema.sql` | DB v1(테이블, RLS, RPC, 저장소 정책). 먼저 실행 |
| `supabase/schema_v2.sql` | DB v2(오류노트, AI 사용량, 갤러리, 포트폴리오 등). 두 번째로 실행. 여러 번 실행해도 안전 |
| `supabase/provision.mjs` | 교사 1 + 학생 162 계정 생성, 무작위 8자 비밀번호를 `passwords.csv`로 저장 |
| `supabase/functions/ai/index.ts` | AI Edge Function(`proofread`, `feedback`). 선택 사항 |
| `SETUP.md` | 한국어 설치 안내 |

## 3. 현재 상태 (2026-12-04 기준)
- 앱·DB·AI 함수 코딩 완료. 임시 Postgres와 가짜 서버로 검증함(이중 예약 차단, 학생 간 격리, 동의 전 갤러리 비공개, AI 한도 등).
- **미검증**: 실제 Supabase, 실제 Anthropic API, 실제 스마트폰 화면.
- **배포 미완료.** 클라우드 작업 공간은 Supabase·Netlify·Vercel·Cloudflare에 접속이 차단되고, Supabase 로그인은 사람이 해야 해서 막혔음.
- 아직 만들지 않은 것: Supabase 프로젝트, 계정 162개, 배포 사이트, AI 함수 배포.

## 4. 해야 할 일(순서)
1. supabase.com에서 프로젝트 생성(지역 Seoul). Authentication → 가입 허용(Allow new users to sign up) **끄기**.
2. SQL Editor에서 `schema.sql` 실행 → `schema_v2.sql` 실행.
3. Project URL, anon(publishable) 키, secret 키 확인.
4. `supabase/provision.mjs` 실행(secret 키 필요, 환경변수로만 전달). 만들어진 `passwords.csv`는 교사만 보관, 절대 공개·업로드 금지.
5. `index.html`의 `CONFIG`에 URL과 anon 키 입력(secret 키는 넣지 않기).
6. Netlify 등 정적 호스팅에 `index.html` 배포(아티팩트 화면은 외부 접속을 막아 Supabase가 동작하지 않으므로 자체 호스팅 필요).
7. (선택) `supabase secrets set ANTHROPIC_API_KEY=...` 후 `supabase functions deploy ai --no-verify-jwt`.
8. `SETUP.md`의 점검 목록으로 학생·교사 흐름 확인.

## 5. 확인이 필요한 점
- 교시별 시작 시각(08:50…)은 임시값. 앱 안 진로상담 → 달력·일정에서 수정.
- 글쓰기 도우미·AI 피드백 사용 시 학생 글이 Anthropic으로, 데이터는 Supabase(해외)에 저장됨. 학교 개인정보 담당자와 국외 이전 고지·동의 확인 필요.
- AI 기본 모델명 `claude-sonnet-5-5`가 현재 사용 가능한지 확인. 하루 한도(학생 20, 교사 300)는 임의 값이므로 조정.
- 푸시 알림 없음. 갤러리는 텍스트만 공개.

## 6. 붙여넣을 프롬프트
```
이 폴더의 HANDOFF.md와 SETUP.md를 먼저 읽어.
목표: 인산정진로상담부 앱을 내 Supabase 프로젝트와 Netlify에 배포하는 것.
내 컴퓨터에서 실행하니 CLI(supabase, netlify)를 설치·사용해도 돼.
비밀번호·키는 내가 직접 입력할게. 로그인이나 키가 필요하면 멈추고 알려줘.
순서: 1) 필요한 CLI와 Node 확인 2) supabase 로그인·프로젝트 연결(내가 안내받아 직접 수행)
3) schema.sql → schema_v2.sql 적용 4) provision.mjs 실행(secret 키는 환경변수로만)
5) index.html의 CONFIG에 URL과 anon 키 반영 6) Netlify 배포 7) SETUP.md 점검 목록으로 확인.
passwords.csv와 secret 키는 절대 커밋·업로드하지 말고 .gitignore에 넣어.
각 단계가 끝나면 결과를 짧게 보고해.
```
