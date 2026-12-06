-- TRACK additive features. Existing application tables and records are not dropped or replaced.
create table if not exists public.track_chat_messages (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.companies(id) on delete cascade,
 sender_id uuid not null references public.profiles(id) on delete cascade,
 recipient_id uuid references public.profiles(id) on delete set null,
 sender_name text not null default 'مستخدم TRACK',
 message text not null check(char_length(message) between 1 and 2000),
 attachment_url text,
 created_at timestamptz not null default now(),
 read_at timestamptz,
 constraint track_chat_not_self check(recipient_id is null or recipient_id<>sender_id)
);
create index if not exists track_chat_company_created_idx on public.track_chat_messages(company_id,created_at desc);
create index if not exists track_chat_recipient_unread_idx on public.track_chat_messages(recipient_id,created_at desc) where read_at is null;
alter table public.track_chat_messages enable row level security;
grant select,insert on public.track_chat_messages to authenticated;
grant update(read_at) on public.track_chat_messages to authenticated;
create policy track_chat_select_company_participants on public.track_chat_messages for select to authenticated using(
 exists(select 1 from public.company_members mine where mine.company_id=track_chat_messages.company_id and mine.user_id=(select auth.uid()) and mine.is_active)
 and (recipient_id is null or sender_id=(select auth.uid()) or recipient_id=(select auth.uid())
 or exists(select 1 from public.company_members mgr where mgr.company_id=track_chat_messages.company_id and mgr.user_id=(select auth.uid()) and mgr.is_active and mgr.role in('owner','admin','dispatcher')))
);
create policy track_chat_insert_sender_member on public.track_chat_messages for insert to authenticated with check(
 sender_id=(select auth.uid())
 and exists(select 1 from public.company_members mine where mine.company_id=track_chat_messages.company_id and mine.user_id=(select auth.uid()) and mine.is_active)
 and (recipient_id is null or exists(select 1 from public.company_members target where target.company_id=track_chat_messages.company_id and target.user_id=track_chat_messages.recipient_id and target.is_active))
);
create policy track_chat_recipient_mark_read on public.track_chat_messages for update to authenticated using(recipient_id=(select auth.uid())) with check(recipient_id=(select auth.uid()));

create table if not exists public.track_delivery_zones(
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.companies(id) on delete cascade,
 name text not null check(char_length(name) between 2 and 100),
 polygon jsonb not null check(jsonb_typeof(polygon)='array' and jsonb_array_length(polygon)>=3),
 is_active boolean not null default true,
 created_by uuid not null references public.profiles(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists track_delivery_zones_company_idx on public.track_delivery_zones(company_id,is_active);
alter table public.track_delivery_zones enable row level security;
grant select,insert,update,delete on public.track_delivery_zones to authenticated;
create policy track_zones_select_company_members on public.track_delivery_zones for select to authenticated using(
 exists(select 1 from public.company_members cm where cm.company_id=track_delivery_zones.company_id and cm.user_id=(select auth.uid()) and cm.is_active)
);
create policy track_zones_insert_company_managers on public.track_delivery_zones for insert to authenticated with check(
 created_by=(select auth.uid()) and exists(select 1 from public.company_members cm where cm.company_id=track_delivery_zones.company_id and cm.user_id=(select auth.uid()) and cm.is_active and cm.role in('owner','admin','dispatcher'))
);
create policy track_zones_update_company_managers on public.track_delivery_zones for update to authenticated using(
 exists(select 1 from public.company_members cm where cm.company_id=track_delivery_zones.company_id and cm.user_id=(select auth.uid()) and cm.is_active and cm.role in('owner','admin','dispatcher'))
) with check(
 exists(select 1 from public.company_members cm where cm.company_id=track_delivery_zones.company_id and cm.user_id=(select auth.uid()) and cm.is_active and cm.role in('owner','admin','dispatcher'))
);
create policy track_zones_delete_company_managers on public.track_delivery_zones for delete to authenticated using(
 exists(select 1 from public.company_members cm where cm.company_id=track_delivery_zones.company_id and cm.user_id=(select auth.uid()) and cm.is_active and cm.role in('owner','admin','dispatcher'))
);

create table if not exists public.track_zone_events(
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references public.companies(id) on delete cascade,
 zone_id uuid not null references public.track_delivery_zones(id) on delete cascade,
 courier_id uuid not null references public.profiles(id) on delete cascade,
 event_type text not null check(event_type in('entered','exited')),
 latitude double precision not null check(latitude between -90 and 90),
 longitude double precision not null check(longitude between -180 and 180),
 recorded_at timestamptz not null default now()
);
create index if not exists track_zone_events_company_time_idx on public.track_zone_events(company_id,recorded_at desc);
create index if not exists track_zone_events_courier_time_idx on public.track_zone_events(courier_id,recorded_at desc);
alter table public.track_zone_events enable row level security;
grant select,insert on public.track_zone_events to authenticated;
create policy track_zone_events_select_related on public.track_zone_events for select to authenticated using(
 courier_id=(select auth.uid()) or exists(select 1 from public.company_members cm where cm.company_id=track_zone_events.company_id and cm.user_id=(select auth.uid()) and cm.is_active and cm.role in('owner','admin','dispatcher'))
);
create policy track_zone_events_insert_courier_self on public.track_zone_events for insert to authenticated with check(
 courier_id=(select auth.uid())
 and exists(select 1 from public.company_members cm where cm.company_id=track_zone_events.company_id and cm.user_id=(select auth.uid()) and cm.is_active and cm.role='courier')
 and exists(select 1 from public.track_delivery_zones z where z.id=track_zone_events.zone_id and z.company_id=track_zone_events.company_id and z.is_active)
);

create policy profiles_select_company_managers on public.profiles for select to authenticated using(
 id=(select auth.uid()) or exists(
  select 1 from public.company_members mine join public.company_members target on target.company_id=mine.company_id
  where mine.user_id=(select auth.uid()) and mine.is_active and mine.role in('owner','admin','dispatcher')
  and target.user_id=profiles.id and target.is_active
 )
);

create or replace view public.track_courier_performance with(security_invoker=true) as
select cm.company_id,cm.user_id as courier_id,
 coalesce(nullif(p.full_name,''),p.username,'مندوب') as courier_name,
 count(d.id)::integer as total_deliveries,
 count(d.id) filter(where d.status='delivered')::integer as delivered_count,
 count(d.id) filter(where d.status='failed')::integer as failed_count,
 count(d.id) filter(where d.status in('pending','accepted','picked_up','in_transit'))::integer as active_count,
 round(100.0*count(d.id) filter(where d.status='delivered')/nullif(count(d.id),0),1) as completion_rate,
 round(100.0*count(d.id) filter(where d.status='delivered' and (d.estimated_delivery_at is null or d.delivered_at<=d.estimated_delivery_at))/nullif(count(d.id) filter(where d.status='delivered'),0),1) as on_time_rate,
 round(avg(extract(epoch from(d.delivered_at-d.created_at))/60.0) filter(where d.status='delivered' and d.delivered_at is not null),1) as avg_delivery_minutes
from public.company_members cm join public.profiles p on p.id=cm.user_id
left join public.deliveries d on d.company_id=cm.company_id and d.courier_id=cm.user_id
where cm.is_active and cm.role='courier'
group by cm.company_id,cm.user_id,p.full_name,p.username;
grant select on public.track_courier_performance to authenticated;

do $$
begin
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='track_chat_messages') then alter publication supabase_realtime add table public.track_chat_messages; end if;
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='track_delivery_zones') then alter publication supabase_realtime add table public.track_delivery_zones; end if;
 if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='track_zone_events') then alter publication supabase_realtime add table public.track_zone_events; end if;
end $$;
