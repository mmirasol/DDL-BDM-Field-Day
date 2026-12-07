-- DDL BDM Field Day: schema. Supabase Other-Dashboard (tfpgywqmwnjesesfcmcg).
--
-- bdm_booking  one row per GHL calendar event or blocked slot for the four BDMs.
--              Written only by bdm_ingest(), which n8n calls at 8am Melbourne.
-- bdm_sync     one row per pull, for the page's "Data as of".
-- bdm_viewer   the emails allowed to read the page. Other Other-Dashboard logins
--              (returns, sales map) cannot read bookings.
-- bdm_secret   sha256 of the ingest secret held in n8n's credential store.

create table if not exists bdm_booking (
  id           text primary key,            -- GHL event id
  kind         text not null check (kind in ('appointment', 'blocked')),
  bdm          text not null,
  ghl_user_id  text not null,
  calendar_id  text,
  title        text,
  start_at     timestamptz not null,
  end_at       timestamptz not null,
  status       text,                        -- GHL appointmentStatus; null for blocked slots
  contact_id   text,
  address      text,
  ghl_updated  timestamptz,
  synced_at    timestamptz not null default now()
);
create index if not exists bdm_booking_start_idx on bdm_booking (start_at);

create table if not exists bdm_sync (
  id          bigserial primary key,
  ran_at      timestamptz not null default now(),
  range_from  timestamptz not null,
  range_to    timestamptz not null,
  rows        int not null
);

create table if not exists bdm_viewer (email text primary key);
create table if not exists bdm_secret (id int primary key default 1 check (id = 1), hash text not null);

alter table bdm_booking enable row level security;
alter table bdm_sync    enable row level security;
alter table bdm_viewer  enable row level security;
alter table bdm_secret  enable row level security;   -- no policies: nobody reads it through the API

create or replace function bdm_is_viewer() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from bdm_viewer where lower(email) = lower(coalesce(auth.jwt() ->> 'email', '')));
$$;

drop policy if exists bdm_booking_read on bdm_booking;
drop policy if exists bdm_sync_read    on bdm_sync;
drop policy if exists bdm_viewer_read  on bdm_viewer;
create policy bdm_booking_read on bdm_booking for select to authenticated using (bdm_is_viewer());
create policy bdm_sync_read    on bdm_sync    for select to authenticated using (bdm_is_viewer());
create policy bdm_viewer_read  on bdm_viewer  for select to authenticated using (lower(email) = lower(auth.jwt() ->> 'email'));

-- The secret comes in the x-bdm-ingest request header, from n8n's credential.
-- n8n posts every event in [p_from, p_to). Rows in that window that GHL no
-- longer returns are removed; everything else is replaced. Returns the count.
create or replace function bdm_ingest(p_from timestamptz, p_to timestamptz, p_rows jsonb)
returns int language plpgsql security definer set search_path = public, extensions as $$
declare n int;
begin
  if not exists (select 1 from bdm_secret where hash = encode(digest(coalesce(current_setting('request.headers', true)::jsonb ->> 'x-bdm-ingest', ''), 'sha256'), 'hex')) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  if jsonb_typeof(p_rows) <> 'array' then raise exception 'p_rows must be an array'; end if;

  delete from bdm_booking
   where start_at >= p_from and start_at < p_to
     and id not in (select r->>'id' from jsonb_array_elements(p_rows) r);

  insert into bdm_booking (id, kind, bdm, ghl_user_id, calendar_id, title, start_at, end_at, status, contact_id, address, ghl_updated, synced_at)
  select r->>'id', r->>'kind', r->>'bdm', r->>'ghl_user_id', nullif(r->>'calendar_id',''), r->>'title',
         (r->>'start_at')::timestamptz, (r->>'end_at')::timestamptz, nullif(r->>'status',''),
         nullif(r->>'contact_id',''), nullif(r->>'address',''), nullif(r->>'ghl_updated','')::timestamptz, now()
    from jsonb_array_elements(p_rows) r
  on conflict (id) do update set
    kind = excluded.kind, bdm = excluded.bdm, ghl_user_id = excluded.ghl_user_id, calendar_id = excluded.calendar_id,
    title = excluded.title, start_at = excluded.start_at, end_at = excluded.end_at, status = excluded.status,
    contact_id = excluded.contact_id, address = excluded.address, ghl_updated = excluded.ghl_updated, synced_at = now();
  get diagnostics n = row_count;

  insert into bdm_sync (range_from, range_to, rows) values (p_from, p_to, n);
  return n;
end $$;

drop function if exists bdm_ingest(text, timestamptz, timestamptz, jsonb);
revoke all on function bdm_ingest(timestamptz, timestamptz, jsonb) from public;
grant execute on function bdm_ingest(timestamptz, timestamptz, jsonb) to anon;
