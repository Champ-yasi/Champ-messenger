-- چمپ — اسکریپت راه‌اندازی دیتابیس (نسخه اصلاح‌شده — قابل اجرای چندباره)

-- ۱) جدول‌ها
create table if not exists public.profiles (
  uid uuid primary key references auth.users(id) on delete cascade,
  handle text unique not null,
  name text not null,
  bio text default '',
  avatar text,
  last_seen timestamptz default now(),
  last_seen_privacy text default 'everyone',
  blocked text[] default '{}',
  devices jsonb default '[]'
);

create table if not exists public.chats (
  id text primary key,
  type text not null,
  name text,
  about text,
  avatar text,
  handle text unique,
  link text unique,
  members text[] not null default '{}',
  owner_id uuid,
  admins jsonb default '{}'::jsonb,
  pinned text[] default '{}',
  dm_key text unique,
  created_at timestamptz default now()
);

create table if not exists public.messages (
  id text primary key,
  chat_id text not null references public.chats(id) on delete cascade,
  sender_id uuid,
  at timestamptz default now(),
  kind text not null,
  text text,
  data_url text,
  file_name text,
  size bigint,
  duration int,
  location jsonb,
  poll jsonb,
  reactions jsonb default '[]'::jsonb,
  fwd_from text
);

create index if not exists idx_messages_chat on public.messages(chat_id, at);
create index if not exists idx_chats_members on public.chats using gin(members);

-- ۲) امنیت سطح ردیف
alter table public.profiles enable row level security;
alter table public.chats enable row level security;
alter table public.messages enable row level security;

drop policy if exists "profiles_select" on public.profiles;
drop policy if exists "profiles_insert" on public.profiles;
drop policy if exists "profiles_update" on public.profiles;
drop policy if exists "profiles_delete" on public.profiles;
create policy "profiles_select" on public.profiles for select using (true);
create policy "profiles_insert" on public.profiles for insert with check (auth.uid() = uid);
create policy "profiles_update" on public.profiles for update using (auth.uid() = uid);
create policy "profiles_delete" on public.profiles for delete using (auth.uid() = uid);

drop policy if exists "chats_select" on public.chats;
drop policy if exists "chats_insert" on public.chats;
drop policy if exists "chats_update" on public.chats;
drop policy if exists "chats_delete" on public.chats;
create policy "chats_select" on public.chats for select using (true);
create policy "chats_insert" on public.chats for insert with check (auth.uid() is not null);
create policy "chats_update" on public.chats for update using (auth.uid() is not null);
create policy "chats_delete" on public.chats for delete using (auth.uid() is not null);

drop policy if exists "messages_select" on public.messages;
drop policy if exists "messages_insert" on public.messages;
drop policy if exists "messages_update" on public.messages;
drop policy if exists "messages_delete" on public.messages;
create policy "messages_select" on public.messages for select using (true);
create policy "messages_insert" on public.messages for insert with check (auth.uid() is not null);
create policy "messages_update" on public.messages for update using (auth.uid() is not null);
create policy "messages_delete" on public.messages for delete using (auth.uid() is not null);

-- ۳) فعال‌سازی Realtime (اگر قبلاً اضافه شده باشد، رد می‌شود)
do $$ begin
  alter publication supabase_realtime add table public.messages;
exception when duplicate_object then null;
          when undefined_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.chats;
exception when duplicate_object then null;
          when undefined_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.profiles;
exception when duplicate_object then null;
          when undefined_object then null; end $$;

-- ۴) استوریج برای عکس/فیلم/ویس (اگر دسترسی نبود، خطا نمی‌دهد — از UI بسازید)
do $$ begin
  insert into storage.buckets (id, name, public) values ('media','media', true)
  on conflict (id) do nothing;
exception when insufficient_privilege then null;
          when others then null; end $$;

do $$ begin
  drop policy if exists "media_insert" on storage.objects;
  drop policy if exists "media_select" on storage.objects;
  drop policy if exists "media_update" on storage.objects;
  create policy "media_insert" on storage.objects for insert with check (bucket_id = 'media' and auth.uid() is not null);
  create policy "media_select" on storage.objects for select using (bucket_id = 'media');
  create policy "media_update" on storage.objects for update using (bucket_id = 'media' and auth.uid() is not null);
exception when insufficient_privilege then null;
          when others then null; end $$;
