# 낱말 지도로 걷는 대이작도 — 변경 기록 (관리자용)

주소(정식): https://dkdzma76-cmd.github.io/work-pages/daeijakdo-pzpanf/
데모: https://dkdzma76-cmd.github.io/work-pages/daeijakdo-pzpanf-demo/
만드는 도구: `tools/daeijakdo-pzpanf/` (`python3 build.py demo` 또는 `prod`)
DB 접두어: `daeijakdo_pzpanf_`

## 1.0.0 · 2026-12-11 · 정식 배포
- Supabase `jinro-compass`에 표 3개(`daeijakdo_pzpanf_students`, `_settings`, `_versions`)와 함수 10개 추가: `supabase/sql/daeijakdo-pzpanf/schema.sql`
  - 표는 직접 읽고 쓸 수 없음(RLS 켜고 정책 없음, anon·authenticated 권한 회수). 화면은 함수로만 접근
  - 학생 비밀번호·교사 코드는 bcrypt로 암호화해 저장. 학생은 5번 틀리면 10분, 교사 코드는 10번 틀리면 10분 잠금
- 학생: 처음 들어올 때 비밀번호를 두 번 넣어 직접 만듦, 교사·관리자가 초기화하면 다음에 새로 만듦
- 교사: 관리자가 정한 교사 코드로 들어감(처음에는 코드가 없어 관리자가 먼저 정해야 함)
- 관리자: 인산정 관리자 계정(admin)으로 로그인, 버전 기록은 DB에서 관리자만 읽음
- 화면은 데모(0.1.0)와 같고, 서버 연결만 바뀜. 외부 라이브러리 없이 fetch로 Supabase 호출
- 허브 pages.json에 등록(상태: 준비 중)

## 0.1.0 · 2026-12-11 · 데모
- 처음 만듦. 대이작도 관광포인트 5곳 한자어 학습지(워밍업, 포인트 ①~⑤, 마무리)를 웹 학습지로 옮김
- 학생 화면: 반 코드 + 번호와 이름 + 학생이 직접 만드는 숫자 4자리 비밀번호로 들어감, 입력하면 1.5초 뒤 자동 저장, 자동 채점·꺾은선그래프 그리기
- 교사 화면: 교사 코드로 들어감, 학생별 진행률·채점·최근 저장, 안내판 글 모아 보기, 답 보기(읽기 전용), 학생 비밀번호 초기화
- 관리자 화면: 학생 관리(교사 기능 + 학생 삭제), 설정(교사 코드·반 코드), 버전 기록
- 데모는 가짜 학생 6명, 이 브라우저 안에서만 저장(실제 DB에 쓰지 않음)
- 지도: 인천섬에듀투어(인천광역시교육청) 대이작도 지도 이미지 사용
