# 주민이 선생님 (연제구 평생학습 재능 나눔 플랫폼)

빌드 없이 동작하는 단일 HTML 사이트입니다. 데이터는 Supabase에 저장되고, Vercel에 정적 사이트로 배포합니다.

```
index.html           화면 전체 (HTML + CSS + JS, Supabase 연결 코드 포함)
privacy.html         개인정보 처리방침 (○○○ 빈칸은 운영 기관이 채워야 함)
supabase/schema.sql  테이블, 보안 정책(RLS), 함수, 예시 데이터
```

## 1. Supabase 준비

1. https://supabase.com 에서 새 프로젝트를 만듭니다. 리전은 `Northeast Asia (Seoul)`을 권장합니다.
2. 왼쪽 메뉴에서 **SQL Editor**를 열고 `supabase/schema.sql` 내용을 붙여넣은 뒤 **Run**을 누릅니다.
   - 맨 아래 예시 데이터가 필요 없으면 해당 `insert` 문을 지우고 실행하세요.
3. **Project Settings → API**에서 두 값을 복사합니다.
   - Project URL (예: `https://abcd1234.supabase.co`)
   - `anon` `public` 키

## 2. 연결 정보 넣기

`index.html`에서 아래 두 줄을 찾아 값을 채웁니다.

```js
const SUPABASE_URL = 'https://abcd1234.supabase.co';
const SUPABASE_ANON_KEY = 'eyJhbGciOi...';
```

- anon 키는 원래 브라우저에 공개되는 키라서 깃허브에 올려도 괜찮습니다. 데이터는 RLS 정책으로 보호됩니다.
- **`service_role` 키는 절대 넣지 마세요.** 이 키는 모든 보안을 우회합니다.
- 두 값을 비워 두면 예시 데이터로 동작하는 **데모 모드**가 됩니다.

## 3. GitHub에 올리기

```powershell
git init
git add .
git commit -m "주민이 선생님 첫 버전"
git branch -M main
git remote add origin https://github.com/<계정>/<저장소>.git
git push -u origin main
```

## 4. Vercel로 배포

1. https://vercel.com → **Add New → Project** → 방금 만든 GitHub 저장소를 Import 합니다.
2. Framework Preset은 **Other**, Build Command와 Output Directory는 비워 둡니다.
3. **Deploy**를 누르면 끝입니다. 이후 `main`에 push할 때마다 자동으로 다시 배포됩니다.

## 데이터 구조

| 테이블 | 내용 | 브라우저(anon)에서 할 수 있는 일 |
|---|---|---|
| `courses` | 모집 중인 강좌 | 조회 (`is_open = true`만) |
| `applications` | 수강 신청 (이름, 연락처) | 등록만. 조회 불가 |
| `proposals` | 주민 강좌 제안 | 조회 (`is_visible = true`만), 등록 |
| `votes` | 듣고 싶어요 | 등록만 |
| `clubs` | 학습동아리 | 조회 |
| `club_inquiries` | 동아리 가입 문의 (이름, 연락처) | 등록만. 조회 불가 |

- 신청 인원과 듣고 싶어요 수는 `course_counts()`, `proposal_counts()` 함수로 숫자만 받아 옵니다. 개인정보는 화면에 내려오지 않습니다.
- 정원이 찬 강좌에 신청하면 DB 트리거가 자동으로 `waitlist = true`(대기)로 저장합니다.
- 신청 취소와 듣고 싶어요 취소는 신청한 브라우저에 저장된 토큰이 있어야만 됩니다.

## 운영자가 할 일 (Supabase 대시보드 → Table Editor)

- **강좌 등록·마감:** `courses`에 행을 추가합니다. 마감하려면 `is_open`을 `false`로 바꿉니다.
- **신청자 명단:** `applications`를 `course_id`로 필터해서 봅니다. `waitlist = true`는 대기자입니다. CSV 내보내기도 됩니다.
- **부적절한 제안 숨기기:** `proposals`에서 `is_visible`을 `false`로 바꿉니다.
- **동아리 문의 확인:** `club_inquiries`를 봅니다.

## 공개 전에 확인할 것

- **개인정보:** 이름과 연락처를 받습니다. 신청 창의 동의 문구("강좌가 끝나면 파기")와 실제 운영이 맞는지 확인하고, 개인정보 처리방침 링크를 footer에 추가하세요.
- **도배 방지:** 로그인 없이 누구나 등록할 수 있는 구조입니다. 운영 중 스팸이 생기면 Supabase Auth(카카오/휴대폰 로그인)나 Cloudflare Turnstile 추가를 검토하세요.
- **문구:** header와 footer의 '시안' 표시, 예시 데이터를 실제 내용으로 바꾸세요.
