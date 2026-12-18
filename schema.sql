-- Tiny Pager: run this once in Supabase -> SQL Editor.
-- No accounts. A random secret is created in the browser when a number is claimed;
-- only its SHA-256 hash is stored here. Tables are locked; everything goes through functions.

create extension if not exists pgcrypto with schema extensions;

create table if not exists public.numbers (
  num         text primary key check (num ~ '^[0-9]{3,6}$'),
  secret_hash text not null,
  created_at  timestamptz not null default now(),
  last_seen   timestamptz not null default now()
);

create table if not exists public.messages (
  id         bigint generated always as identity primary key,
  to_num     text not null references public.numbers(num) on delete cascade,
  from_num   text not null,
  body       text not null check (char_length(body) between 1 and 140),
  created_at timestamptz not null default now()
);
create index if not exists messages_to_idx on public.messages (to_num, id desc);

alter table public.numbers  enable row level security;
alter table public.messages enable row level security;
revoke all on public.numbers, public.messages from anon, authenticated;

-- internal helper
create or replace function public._owns(p_num text, p_secret text)
returns boolean language sql security definer set search_path = public, extensions as $$
  select exists (
    select 1 from public.numbers
    where num = p_num and secret_hash = encode(digest(p_secret, 'sha256'), 'hex')
  );
$$;
revoke execute on function public._owns(text, text) from public, anon, authenticated;

create or replace function public.number_exists(p_num text)
returns boolean language sql security definer set search_path = public as $$
  select exists (select 1 from public.numbers where num = p_num);
$$;

create or replace function public.claim_number(p_num text, p_secret text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  if p_num !~ '^[0-9]{3,6}$' then raise exception 'Numbers are 3 to 6 digits'; end if;
  if coalesce(length(p_secret), 0) < 32 then raise exception 'Invalid secret'; end if;
  -- numbers nobody has touched for 30 days become free again
  delete from public.numbers where num = p_num and last_seen < now() - interval '30 days';
  begin
    insert into public.numbers (num, secret_hash)
    values (p_num, encode(digest(p_secret, 'sha256'), 'hex'));
  exception when unique_violation then
    raise exception 'That number is already taken';
  end;
end $$;

create or replace function public.send_message(p_from text, p_secret text, p_to text, p_body text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  if not public._owns(p_from, p_secret) then raise exception 'This isn''t your number'; end if;
  if not exists (select 1 from public.numbers where num = p_to) then raise exception 'Nobody has that number yet'; end if;
  if char_length(trim(p_body)) not between 1 and 140 then raise exception 'Messages are 1 to 140 characters'; end if;
  -- simple rate limit: max 20 messages per minute per sender
  if (select count(*) from public.messages where from_num = p_from and created_at > now() - interval '1 minute') >= 20 then
    raise exception 'Slow down a little 🐢';
  end if;
  insert into public.messages (to_num, from_num, body) values (p_to, p_from, trim(p_body));
  update public.numbers set last_seen = now() where num = p_from;
end $$;

create or replace function public.get_inbox(p_num text, p_secret text)
returns table (id bigint, from_num text, body text, created_at timestamptz)
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not public._owns(p_num, p_secret) then raise exception 'This isn''t your number'; end if;
  update public.numbers set last_seen = now() where num = p_num;
  return query
    select m.id, m.from_num, m.body, m.created_at
    from public.messages m where m.to_num = p_num
    order by m.id desc limit 50;
end $$;

create or replace function public.release_number(p_num text, p_secret text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  if public._owns(p_num, p_secret) then
    delete from public.numbers where num = p_num;  -- messages cascade
  end if;
end $$;

grant execute on function
  public.number_exists(text),
  public.claim_number(text, text),
  public.send_message(text, text, text, text),
  public.get_inbox(text, text),
  public.release_number(text, text)
to anon, authenticated;
