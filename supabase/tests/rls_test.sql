\set ON_ERROR_STOP 1
insert into auth.users values ('11111111-1111-1111-1111-111111111111'), ('22222222-2222-2222-2222-222222222222');

-- Alice writes a list and items.
set role authenticated;
set request.jwt.claim.sub = '11111111-1111-1111-1111-111111111111';
insert into lists (id, title, created_at, updated_at) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'Best films', now(), '2026-11-30 10:00:00+00');
insert into items (id, list_id, name, rank_key, created_at, updated_at) values
  ('bbbbbbbb-0000-0000-0000-000000000001', 'aaaaaaaa-0000-0000-0000-000000000001', 'Heat', 'V', now(), now()),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'aaaaaaaa-0000-0000-0000-000000000001', 'Alien', 'a', now(), now()),
  ('bbbbbbbb-0000-0000-0000-000000000003', 'aaaaaaaa-0000-0000-0000-000000000001', 'Up', null, now(), now());
select 'owner set' as check, owner_id = auth.uid() as ok from lists;

-- Last write wins: an older update is ignored, a newer one applies.
update lists set title = 'stale', updated_at = '2026-11-30 09:00:00+00' where id = 'aaaaaaaa-0000-0000-0000-000000000001';
select 'stale update ignored' as check, title = 'Best films' as ok from lists;
update lists set title = 'Best films ever', updated_at = '2026-11-30 11:00:00+00' where id = 'aaaaaaaa-0000-0000-0000-000000000001';
select 'newer update applied' as check, title = 'Best films ever' as ok from lists;

-- Upsert path the app uses.
insert into lists (id, title, created_at, updated_at) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'via upsert', now(), '2026-11-30 12:00:00+00')
  on conflict (id) do update set title = excluded.title, updated_at = excluded.updated_at;
select 'upsert applied' as check, title = 'via upsert' as ok from lists;

insert into share_links (list_id, token) values ('aaaaaaaa-0000-0000-0000-000000000001', 'tok_aaaaaaaaaaaaaaaaaaaa');
insert into storage.objects (bucket_id, name) values ('photos', '11111111-1111-1111-1111-111111111111/x.jpg');

-- Bob sees nothing of Alice's and cannot write into her list.
set request.jwt.claim.sub = '22222222-2222-2222-2222-222222222222';
select 'bob sees no lists' as check, count(*) = 0 as ok from lists;
select 'bob sees no items' as check, count(*) = 0 as ok from items;
select 'bob sees no links' as check, count(*) = 0 as ok from share_links;
select 'bob sees no photos' as check, count(*) = 0 as ok from storage.objects;
update lists set title = 'hacked', updated_at = '2030-01-01' ;
do $$ begin
  begin
    insert into items (id, list_id, name, created_at, updated_at) values
      ('bbbbbbbb-0000-0000-0000-000000000009', 'aaaaaaaa-0000-0000-0000-000000000001', 'x', now(), now());
    raise exception 'FAIL: bob inserted into alice list';
  exception when insufficient_privilege then raise notice 'ok: bob blocked from alice list';
  end;
  begin
    insert into storage.objects (bucket_id, name) values ('photos', '11111111-1111-1111-1111-111111111111/evil.jpg');
    raise exception 'FAIL: bob wrote into alice photos';
  exception when insufficient_privilege then raise notice 'ok: bob blocked from alice photos';
  end;
  begin
    insert into lists (id, owner_id, title, created_at, updated_at) values
      ('aaaaaaaa-0000-0000-0000-000000000002', '11111111-1111-1111-1111-111111111111', 'spoof', now(), now());
    raise exception 'FAIL: bob created a list as alice';
  exception when insufficient_privilege then raise notice 'ok: bob cannot spoof owner';
  end;
end $$;

-- Anyone with the token sees the ranked items in order, without unranked ones.
reset request.jwt.claim.sub;
set role anon;
select 'shared list via token' as check,
  (get_shared_list('tok_aaaaaaaaaaaaaaaaaaaa')->>'title') = 'via upsert'
  and json_array_length(get_shared_list('tok_aaaaaaaaaaaaaaaaaaaa')->'items') = 2
  and (get_shared_list('tok_aaaaaaaaaaaaaaaaaaaa')->'items'->0->>'name') = 'Heat' as ok;
select 'wrong token gives nothing' as check, get_shared_list('nope_nope_nope_nope') is null as ok;
do $$ begin
  begin
    perform 1 from lists;
    raise exception 'FAIL: anon read lists table';
  exception when insufficient_privilege then raise notice 'ok: anon cannot read tables directly';
  end;
end $$;

-- Revoked link stops working.
reset role;
update share_links set revoked_at = now();
set role anon;
select 'revoked link gives nothing' as check, get_shared_list('tok_aaaaaaaaaaaaaaaaaaaa') is null as ok;
reset role;
select 'server cursor set' as check, bool_and(server_updated_at is not null) as ok from items;
