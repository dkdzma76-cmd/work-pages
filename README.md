# work-pages · 업무 페이지

업무용 웹페이지 모음입니다. 첫 화면(`public/index.html`)은 허브 폴더의 `pages.json`(`public/h-…/pages.json`, 폴더 이름은 짐작 못 하게 무작위이며 문서에 적지 않음)에 등록된 페이지를 카드로 보여 줍니다.
새 페이지를 추가하는 규칙은 [CLAUDE.md](CLAUDE.md)에 있습니다.

```
work-pages/
├─ public/                 ← 웹에 공개되는 폴더 (GitHub Pages가 이 폴더만 올림)
│  ├─ h-…/                 ← 업무 허브(무작위 폴더 이름, 주소를 아는 사람만 접속)
│  └─ insanjeong/index.html← 인산정진로상담부 앱
├─ supabase/               ← 웹에 공개되지 않음
│  ├─ functions/ai/        ← 인산정 AI 함수
│  └─ sql/insanjeong/      ← schema.sql, schema_v2.sql, schema_grants.sql, schema_v3_selfpw.sql, schema_v4_admin.sql
├─ docs/insanjeong/        ← 원래 인계 문서(SETUP.md, HANDOFF.md)
└─ (gh-pages 브랜치)        ← public/ 내용만 담긴 배포용 브랜치
```

## 처음 한 번 설정

### 1. GitHub에 올리기
1. GitHub에서 **공개(Public)** 저장소 (학생 명단·비밀번호·비밀 키는 올리지 않음) `work-pages`를 만듭니다. README 추가는 체크하지 않습니다.
2. 이 폴더에서:
   ```powershell
   git init -b main
   git add .
   git commit -m "업무 페이지 초기 구성"
   git remote add origin https://github.com/<내아이디>/work-pages.git
   git push -u origin main
   ```

### 2. Supabase 업무 프로젝트
업무용으로는 기존 프로젝트 `jinro-compass`(Seoul, ref `vdsdjxzgwxrcwzafpvty`)를 다시 켜서 씁니다.
**Authentication → Sign In / Providers → Email → "Allow new users to sign up"을 꺼 둡니다.**

### 3. 웹 공개 (GitHub Pages)
Pages 소스는 `gh-pages` 브랜치입니다. 배포는 CLAUDE.md의 배포 명령으로 `public/`을 그 브랜치에 올립니다.
주소: https://dkdzma76-cmd.github.io/work-pages/ (인산정: .../work-pages/insanjeong/)

## 인산정진로상담부 연결

원래 안내서는 [docs/insanjeong/SETUP.md](docs/insanjeong/SETUP.md)입니다. 파일 위치만 아래처럼 바뀌었습니다.

| 원래 경로 | 이 저장소 경로 |
|---|---|
| `index.html` | `public/insanjeong/index.html` |
| `supabase/schema.sql`, `schema_v2.sql` | `supabase/sql/insanjeong/` |
| `supabase/provision.mjs` | `supabase/sql/insanjeong/provision.mjs` (이 폴더로 이동해서 실행) |
| `supabase/functions/ai/` | 그대로 |

순서 요약:
1. `jinro-compass` 프로젝트 SQL Editor에서 `schema.sql` → `schema_v2.sql` → `schema_grants.sql` → `schema_v3_selfpw.sql` → `schema_v4_admin.sql` 실행 (grants가 없으면 로그인 후 "permission denied" 오류)
2. 계정 비밀번호는 관리자가 정하지 않습니다. 교사가 앱 "계정" 메뉴에서 일회용 코드를 발급하고, 학생이 "비밀번호 만들기"에서 직접 만듭니다. (`provision.mjs`는 계정 생성용 옛 방식)
3. `public/insanjeong/index.html` 위쪽 `CONFIG`에 Project URL과 **공개 키(anon/publishable)** 입력
4. 커밋·푸시 → `https://<사이트>/insanjeong/` 에서 확인
5. 운영을 시작하면 허브 폴더의 `pages.json`(`public/h-…/pages.json`, 폴더 이름은 짐작 못 하게 무작위이며 문서에 적지 않음)의 `status`를 `운영 중`으로 바꿉니다.
