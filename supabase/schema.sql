-- =========================================================
-- 주민이 선생님 : Supabase 스키마
-- Supabase 대시보드 → SQL Editor 에 통째로 붙여넣고 Run 하세요.
-- =========================================================

create extension if not exists pgcrypto;

-- ---------- 테이블 ----------

-- 모집 중인 강좌 (운영자가 대시보드 Table Editor 에서 등록)
create table if not exists public.courses (
  id          uuid primary key default gen_random_uuid(),
  title       text not null check (char_length(title) between 1 and 60),
  category    text not null,
  teacher     text not null check (char_length(teacher) between 1 and 30),
  dong        text not null,
  place       text not null,
  schedule    text not null,
  capacity    int  not null check (capacity > 0),
  fee         text not null default '무료',
  is_open     boolean not null default true,
  created_at  timestamptz not null default now()
);

-- 수강 신청 (개인정보: 이름·연락처. 브라우저에서는 등록만 가능하고 조회는 불가)
create table if not exists public.applications (
  id            uuid primary key,
  course_id     uuid not null references public.courses(id) on delete cascade,
  name          text not null check (char_length(name) between 1 and 20),
  phone         text not null check (phone ~ '^0[0-9]{1,2}-?[0-9]{3,4}-?[0-9]{4}$'),
  cancel_token  uuid not null,
  waitlist      boolean not null default false,
  created_at    timestamptz not null default now()
);
create index if not exists applications_course_idx on public.applications(course_id);

-- 주민 강좌 제안
create table if not exists public.proposals (
  id              uuid primary key,
  title           text not null check (char_length(title) between 1 and 40),
  category        text not null check (char_length(category) <= 10),
  teacher         text not null default '익명 이웃' check (char_length(teacher) between 1 and 20),
  dong            text not null check (char_length(dong) <= 10),
  preferred_time  text not null check (char_length(preferred_time) <= 10),
  description     text not null check (char_length(description) between 1 and 300),
  is_visible      boolean not null default true,   -- 운영자가 false 로 바꾸면 숨김
  created_at      timestamptz not null default now()
);

-- '듣고 싶어요' (브라우저마다 만든 voter_token 으로 1표씩)
create table if not exists public.votes (
  proposal_id  uuid not null references public.proposals(id) on delete cascade,
  voter_token  uuid not null,
  created_at   timestamptz not null default now(),
  primary key (proposal_id, voter_token)
);

-- 학습동아리
create table if not exists public.clubs (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  meets       text not null,
  about       text not null,
  created_at  timestamptz not null default now()
);

-- 동아리 가입 문의 (개인정보: 등록만 가능)
create table if not exists public.club_inquiries (
  id          uuid primary key default gen_random_uuid(),
  club_id     uuid not null references public.clubs(id) on delete cascade,
  name        text not null check (char_length(name) between 1 and 20),
  phone       text not null check (phone ~ '^0[0-9]{1,2}-?[0-9]{3,4}-?[0-9]{4}$'),
  created_at  timestamptz not null default now()
);

-- ---------- 정원 초과 시 자동으로 대기 신청 처리 ----------
create or replace function public.set_waitlist()
returns trigger language plpgsql security definer set search_path = public as $$
declare cap int; taken int;
begin
  select capacity into cap from courses where id = new.course_id and is_open;
  if cap is null then
    raise exception '신청할 수 없는 강좌입니다';
  end if;
  select count(*) into taken from applications where course_id = new.course_id and not waitlist;
  new.waitlist := taken >= cap;
  return new;
end $$;

drop trigger if exists applications_waitlist on public.applications;
create trigger applications_waitlist
  before insert on public.applications
  for each row execute function public.set_waitlist();

-- ---------- 행 수준 보안(RLS) ----------
alter table public.courses        enable row level security;
alter table public.applications   enable row level security;
alter table public.proposals      enable row level security;
alter table public.votes          enable row level security;
alter table public.clubs          enable row level security;
alter table public.club_inquiries enable row level security;

drop policy if exists "강좌 조회" on public.courses;
create policy "강좌 조회" on public.courses for select to anon, authenticated using (is_open);

drop policy if exists "수강 신청 등록" on public.applications;
create policy "수강 신청 등록" on public.applications for insert to anon, authenticated with check (true);

drop policy if exists "제안 조회" on public.proposals;
create policy "제안 조회" on public.proposals for select to anon, authenticated using (is_visible);

drop policy if exists "제안 등록" on public.proposals;
create policy "제안 등록" on public.proposals for insert to anon, authenticated with check (is_visible);

drop policy if exists "듣고 싶어요 등록" on public.votes;
create policy "듣고 싶어요 등록" on public.votes for insert to anon, authenticated with check (true);

drop policy if exists "동아리 조회" on public.clubs;
create policy "동아리 조회" on public.clubs for select to anon, authenticated using (true);

drop policy if exists "동아리 문의 등록" on public.club_inquiries;
create policy "동아리 문의 등록" on public.club_inquiries for insert to anon, authenticated with check (true);

grant select on public.courses, public.proposals, public.clubs to anon, authenticated;
grant insert on public.applications, public.proposals, public.votes, public.club_inquiries to anon, authenticated;

-- ---------- 화면에서 쓰는 함수 (숫자만 돌려주고 개인정보는 노출하지 않음) ----------

-- 강좌별 확정 신청 인원
create or replace function public.course_counts()
returns table(course_id uuid, applied bigint)
language sql stable security definer set search_path = public as $$
  select course_id, count(*) filter (where not waitlist)
  from applications group by course_id
$$;

-- 제안별 '듣고 싶어요' 수
create or replace function public.proposal_counts()
returns table(proposal_id uuid, votes bigint)
language sql stable security definer set search_path = public as $$
  select proposal_id, count(*) from votes group by proposal_id
$$;

-- 신청 취소: 신청할 때 만든 cancel_token 을 아는 브라우저만 취소 가능
create or replace function public.cancel_application(p_id uuid, p_token uuid)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  delete from applications where id = p_id and cancel_token = p_token;
  return found;
end $$;

-- '듣고 싶어요' 취소
create or replace function public.unvote(p_proposal uuid, p_token uuid)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  delete from votes where proposal_id = p_proposal and voter_token = p_token;
  return found;
end $$;

revoke all on function public.course_counts()                 from public;
revoke all on function public.proposal_counts()               from public;
revoke all on function public.cancel_application(uuid, uuid)  from public;
revoke all on function public.unvote(uuid, uuid)              from public;
revoke all on function public.set_waitlist()                  from public;
grant execute on function public.course_counts()                to anon, authenticated;
grant execute on function public.proposal_counts()              to anon, authenticated;
grant execute on function public.cancel_application(uuid, uuid) to anon, authenticated;
grant execute on function public.unvote(uuid, uuid)             to anon, authenticated;

-- ---------- 예시 데이터 (원하지 않으면 이 아래는 지우고 실행) ----------
insert into public.courses (title, category, teacher, dong, place, schedule, capacity, fee) values
('스마트폰으로 사진 잘 찍기','디지털','이미숙','연산5동','연산5동 행정복지센터 2층','매주 화 오후 2시 · 1월 5일부터 4회',12,'무료'),
('손뜨개 수세미 만들기','공예','정옥자','거제2동','거제2동 행정복지센터 강의실','매주 목 오전 10시 · 1월 7일부터 3회',10,'재료비 5천원'),
('엄마표 베트남 쌀국수','요리','응우옌 티 마이','연산8동','연산8동 공유주방','1월 9일 토 오전 11시 · 1회',8,'재료비 1만원'),
('키오스크 주문 연습','디지털','김도윤','연산2동','연산2동 경로당','매주 월 오후 3시 · 1월 4일부터 2회',10,'무료'),
('아침 걷기와 스트레칭','건강','최영호','거제1동','동네 공원 입구 집결','매주 수 오전 7시 · 1월 6일부터 8회',20,'무료'),
('생활 일본어 첫걸음','언어','박서연','연산9동','작은도서관 세미나실','매주 금 저녁 7시 · 1월 8일부터 6회',12,'무료');

insert into public.clubs (name, meets, about) values
('거제 뜨개 사랑방','매주 목 오전 · 거제2동','손뜨개 강좌에서 시작한 모임'),
('연산 사진 산책단','격주 토 오후 · 연산5동','스마트폰 사진 강좌에서 시작한 모임'),
('밤의 일본어 스터디','매주 금 저녁 · 연산9동','생활 일본어 강좌에서 시작한 모임');
