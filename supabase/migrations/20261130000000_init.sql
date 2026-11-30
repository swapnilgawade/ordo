-- Ordo cloud schema: lists, items and share links, plus photo storage.
-- Every row belongs to one person. Row-level security lets people read and
-- write only their own rows. Shared lists are read through get_shared_list().

-- ---------- Tables ----------

create table public.lists (
  id uuid primary key,
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  title text not null check (char_length(title) between 1 and 120),
  description text not null default '',
  created_at timestamptz not null,
  updated_at timestamptz not null,      -- set by the device that made the change
  deleted_at timestamptz,               -- soft delete, so deletes sync
  server_updated_at timestamptz not null default now()  -- sync cursor
);

create table public.items (
  id uuid primary key,
  list_id uuid not null references public.lists (id) on delete cascade,
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  name text not null check (char_length(name) between 1 and 200),
  note text not null default '',
  photo_path text,                      -- path in the "photos" storage bucket
  rank_key text,                        -- null while not ranked yet
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  server_updated_at timestamptz not null default now()
);

create table public.share_links (
  id uuid primary key default gen_random_uuid(),
  list_id uuid not null references public.lists (id) on delete cascade,
  owner_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  token text not null unique check (char_length(token) >= 16),
  created_at timestamptz not null default now(),
  revoked_at timestamptz
);

create index lists_owner_sync_idx on public.lists (owner_id, server_updated_at);
create index items_owner_sync_idx on public.items (owner_id, server_updated_at);
create index items_list_rank_idx on public.items (list_id, rank_key);
create index share_links_list_idx on public.share_links (list_id);

-- ---------- Last write wins, and a server clock for syncing ----------

create or replace function public.ordo_before_write()
returns trigger
language plpgsql
as $$
begin
  -- An older change arriving late must not overwrite a newer one.
  if tg_op = 'UPDATE' and new.updated_at < old.updated_at then
    return old;
  end if;
  -- Rows never change owner.
  if tg_op = 'UPDATE' then
    new.owner_id := old.owner_id;
  end if;
  new.server_updated_at := clock_timestamp();
  return new;
end;
$$;

create trigger lists_before_write before insert or update on public.lists
  for each row execute function public.ordo_before_write();
create trigger items_before_write before insert or update on public.items
  for each row execute function public.ordo_before_write();

-- ---------- Row-level security ----------

alter table public.lists enable row level security;
alter table public.items enable row level security;
alter table public.share_links enable row level security;

create policy "Own lists" on public.lists
  for all to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

create policy "Own items in own lists" on public.items
  for all to authenticated
  using (owner_id = (select auth.uid()))
  with check (
    owner_id = (select auth.uid())
    and exists (
      select 1 from public.lists l
      where l.id = list_id and l.owner_id = (select auth.uid())
    )
  );

create policy "Own share links" on public.share_links
  for all to authenticated
  using (owner_id = (select auth.uid()))
  with check (
    owner_id = (select auth.uid())
    and exists (
      select 1 from public.lists l
      where l.id = list_id and l.owner_id = (select auth.uid())
    )
  );

-- ---------- Reading a shared list ----------

-- Anyone with a live token can read that one list, ranked items only.
create or replace function public.get_shared_list(p_token text)
returns json
language sql
stable
security definer
set search_path = ''
as $$
  select json_build_object(
    'title', l.title,
    'description', l.description,
    'updated_at', l.updated_at,
    'items', coalesce((
      select json_agg(json_build_object('name', i.name, 'note', i.note)
                      order by i.rank_key collate "C")
      from public.items i
      where i.list_id = l.id and i.deleted_at is null and i.rank_key is not null
    ), '[]'::json)
  )
  from public.share_links s
  join public.lists l on l.id = s.list_id
  where s.token = p_token and s.revoked_at is null and l.deleted_at is null;
$$;

revoke all on function public.get_shared_list(text) from public;
grant execute on function public.get_shared_list(text) to anon, authenticated;

-- ---------- Photo storage ----------

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- Photos live under "<user id>/...", and only that user can touch them.
create policy "Own photos: read" on storage.objects
  for select to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "Own photos: add" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "Own photos: change" on storage.objects
  for update to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "Own photos: remove" on storage.objects
  for delete to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
