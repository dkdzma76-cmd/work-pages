# 업무 페이지 저장소 — 작업 규칙

이 저장소는 **업무용**입니다. 짝이 되는 개인용 저장소는 `personal-pages`입니다.

| 항목 | 값 |
|---|---|
| 구분 | 업무 |
| GitHub 저장소 | `dkdzma76-cmd/work-pages` (**공개**. 학생 명단·비밀번호·비밀 키는 절대 올리지 않음). 옛 기록은 비공개 `work-pages-backup` |
| 웹 호스팅 | **GitHub Pages** → https://dkdzma76-cmd.github.io/work-pages/ (`public/` 폴더만 공개, 배포 = `public/`을 `gh-pages` 브랜치로 올림, 1~2분 안에 반영) |
| Supabase 프로젝트 | `jinro-compass` (Seoul, ref `vdsdjxzgwxrcwzafpvty`) → https://vdsdjxzgwxrcwzafpvty.supabase.co |

## 기본 제작 규칙 (2026-12-04 사용자 지정 — 변경 전까지 항상 지킴)

1. **세 가지 화면이 기본:** 모든 프로그램은 관리자 페이지, 교사 페이지, 학생 페이지로 구성합니다.
2. **데모 먼저:** 배포 전에 데모 페이지(가짜 데이터, 실제 DB에 쓰지 않음)를 만들어 사용자에게 보여 주고, 확인을 받은 뒤에만 정식 배포합니다.
   데모는 `public/<slug>-demo/` 에 두고(pages.json에는 등록하지 않음), 정식 주소(`public/<slug>/`)에는 확인 후에만 올립니다.
3. **버전 정보:** 모든 프로그램은 버전 번호와 변경 기록(날짜, 무엇을, 얼마나 바꿨는지)을 둡니다.
   - 버전과 변경 기록은 **관리자(사용자 본인)만** 볼 수 있게 합니다. 교사·학생 화면에는 보이지 않습니다.
   - 바꿀 때마다 버전을 올리고 기록을 추가합니다. 저장소에는 `public/<slug>/CHANGELOG`가 아니라 `docs/<slug>/CHANGELOG.md`에 둡니다(공개 폴더 밖).
4. **개인/업무 먼저 확인:** 만들기 전에 개인용인지 업무용인지 확인받아, 나중에 한꺼번에 옮기는 일이 없게 합니다.
5. **비밀번호는 학생이 직접 만듭니다.** 관리자가 초기 비밀번호를 정해 나눠 주지 않습니다.

## 주소 규칙

- `/work-pages/` 자체에는 아무것도 두지 않습니다(404). 주소 뒷부분을 지워도 목록이 보이지 않게 하기 위해서입니다.
- 허브(목록)는 무작위 이름 폴더에만 둡니다. 허브 링크는 `../<slug>/` 형식입니다.
- 새 앱 주소도 짐작하기 어려운 이름을 권장합니다.

## 새 페이지를 만들기 전에

1. **개인용인지 업무용인지 먼저 사용자에게 확인합니다.** 개인용이면 이 저장소가 아니라 `personal-pages`에서 작업합니다.
2. 페이지 이름(slug)을 정합니다. 영문 소문자와 하이픈만 씁니다. 예: `club-signup`

## 페이지 추가 순서

1. `public/<slug>/index.html`을 만듭니다. 웹 주소는 `https://<사이트>/<slug>/`가 됩니다.
2. 허브 폴더의 `pages.json`(`public/h-…/pages.json`, 폴더 이름은 짐작 못 하게 무작위이며 문서에 적지 않음)에 항목을 추가합니다. 인덱스 페이지에 카드로 보입니다.
   ```json
   { "slug": "club-signup", "title": "동아리 신청", "desc": "한 줄 설명", "icon": "📝", "status": "준비 중", "db": "club_signup_ 접두어", "added": "YYYY-MM-DD" }
   ```
   `status`는 `준비 중` 또는 `운영 중`을 씁니다.
3. DB가 필요하면 `supabase/sql/<slug>/`에 SQL을 둡니다.
4. 커밋·푸시한 뒤 배포: `git subtree split --prefix public -b gh-pages-tmp && git push -f origin gh-pages-tmp:gh-pages && git branch -D gh-pages-tmp` (gh-pages 브랜치 = 웹에 보이는 내용). 다른 호스팅·대시보드는 쓰지 않습니다(GitHub + Supabase만).

## Supabase 프로젝트 하나를 여러 앱이 같이 쓸 때 지킬 것

- **표·함수 이름에 앱 접두어를 붙입니다.** `<slug의 하이픈을 밑줄로>_` 예: `club_signup_members`
  - 예외: `insanjeong`은 첫 앱이라 접두어 없이 `public` 스키마를 씁니다. 다음 이름은 **이미 사용 중이므로 다른 앱에서 쓰지 않습니다**:
    `profiles`, `bookings`, `booking_memos`, `chat_messages`, `closed_slots`, `assigns`, `lessons`, `notices`, `submissions`, `app_settings`, `error_notes`, `ai_usage`, `gallery_posts`, `gallery_stamps`, `portfolio_notes`, `is_teacher()`, 저장소 버킷 `submissions`, Edge Function `ai`
- **로그인 계정은 모든 업무 앱이 공유합니다.** 인산정 학생 162명도 같은 계정 목록에 있습니다.
  그래서 새 앱의 RLS는 `to authenticated using (true)`처럼 "로그인만 하면 허용"으로 쓰지 말고, 앱별 멤버 표(`<접두어>_members`)에 있는 사용자만 허용합니다.
- Edge Function 이름도 `<slug>-기능` 형식으로 씁니다.
- 공개 가입(Allow new users to sign up)은 꺼져 있습니다. 계정은 관리자가 만듭니다.

## 비밀 정보

- 페이지에는 Supabase **공개 키(anon/publishable)**만 넣습니다. secret/service_role 키는 절대 넣지 않습니다.
- `passwords.csv`, `roster.csv`, `.env`는 커밋하지 않습니다(`.gitignore`에 있음).
