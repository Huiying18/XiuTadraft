create type public.account_role as enum ('student', 'staff', 'admin');
create type public.report_status as enum ('pending', 'in_progress', 'completed', 'rejected');

create table public.profiles (
  id uuid primary key references auth.users(id),
  institutional_id text not null unique,
  full_name text not null,
  email text not null unique,
  role public.account_role not null default 'student',
  is_active boolean not null default true,
  faculty text,
  programme text,
  date_of_birth date,
  phone text,
  address text,
  avatar_path text,
  created_at timestamptz not null default now()
);

create table public.facility_locations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text not null unique,
  description text,
  is_active boolean not null default true
);

create table public.facility_rooms (
  id uuid primary key default gen_random_uuid(),
  location_id uuid not null references public.facility_locations(id),
  name text not null,
  code text not null,
  is_active boolean not null default true,
  unique (location_id, code),
  unique (location_id, id)
);

create table public.facility_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  description text,
  is_active boolean not null default true
);

create sequence public.report_code_seq;

create table public.facility_reports (
  id uuid primary key default gen_random_uuid(),
  client_request_id uuid not null unique,
  report_code text not null unique default ('XT-' || nextval('public.report_code_seq')),
  reporter_id uuid not null default auth.uid() references public.profiles(id),
  location_id uuid not null,
  room_id uuid not null,
  category_id uuid not null references public.facility_categories(id),
  description text not null check (char_length(btrim(description)) between 10 and 500),
  photo_path text,
  status public.report_status not null default 'pending',
  admin_remark text,
  rejection_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz,
  foreign key (location_id, room_id) references public.facility_rooms(location_id, id)
);

create table public.report_status_history (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.facility_reports(id),
  changed_by uuid not null references public.profiles(id),
  old_status public.report_status not null,
  new_status public.report_status not null,
  remark text,
  created_at timestamptz not null default now()
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id),
  report_id uuid not null references public.facility_reports(id),
  title text not null,
  body text not null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

create index reports_owner_recent on public.facility_reports (reporter_id, created_at desc);
create index reports_status_recent on public.facility_reports (status, created_at desc);
create index history_report_recent on public.report_status_history (report_id, created_at desc);
create index notifications_owner_recent on public.notifications (user_id, created_at desc);

create schema if not exists xiuta_private;
revoke all on schema xiuta_private from public;
grant usage on schema xiuta_private to authenticated;

create function xiuta_private.current_role()
returns public.account_role
language sql stable security definer set search_path = ''
as $$
  select role from public.profiles where id = auth.uid() and is_active
$$;

revoke all on function xiuta_private.current_role() from public;
grant execute on function xiuta_private.current_role() to authenticated;

alter table public.profiles enable row level security;
alter table public.facility_locations enable row level security;
alter table public.facility_rooms enable row level security;
alter table public.facility_categories enable row level security;
alter table public.facility_reports enable row level security;
alter table public.report_status_history enable row level security;
alter table public.notifications enable row level security;

revoke all on public.profiles, public.facility_locations, public.facility_rooms,
  public.facility_categories, public.facility_reports, public.report_status_history,
  public.notifications from anon, authenticated;
grant select on public.profiles, public.facility_locations, public.facility_rooms,
  public.facility_categories, public.facility_reports, public.report_status_history,
  public.notifications to authenticated;
grant update (full_name, date_of_birth, phone, address, avatar_path) on public.profiles to authenticated;
grant insert (client_request_id, location_id, room_id, category_id, description, photo_path)
  on public.facility_reports to authenticated;
grant usage on sequence public.report_code_seq to authenticated;
grant update (read_at) on public.notifications to authenticated;
grant insert, update on public.facility_locations, public.facility_rooms,
  public.facility_categories to authenticated;

create policy profile_read on public.profiles for select to authenticated
using (id = (select auth.uid()) or (select xiuta_private.current_role()) = 'admin');
create policy profile_edit on public.profiles for update to authenticated
using (id = (select auth.uid()) and (select xiuta_private.current_role()) is not null)
with check (id = (select auth.uid()));

create policy location_read on public.facility_locations for select to authenticated
using ((select xiuta_private.current_role()) = 'admin'
  or (is_active and (select xiuta_private.current_role()) is not null));
create policy room_read on public.facility_rooms for select to authenticated
using ((select xiuta_private.current_role()) = 'admin'
  or (is_active and exists (select 1 from public.facility_locations where id = location_id and is_active)));
create policy category_read on public.facility_categories for select to authenticated
using ((select xiuta_private.current_role()) = 'admin'
  or (is_active and (select xiuta_private.current_role()) is not null));

create policy location_admin on public.facility_locations for all to authenticated
using ((select xiuta_private.current_role()) = 'admin')
with check ((select xiuta_private.current_role()) = 'admin');
create policy room_admin on public.facility_rooms for all to authenticated
using ((select xiuta_private.current_role()) = 'admin')
with check ((select xiuta_private.current_role()) = 'admin');
create policy category_admin on public.facility_categories for all to authenticated
using ((select xiuta_private.current_role()) = 'admin')
with check ((select xiuta_private.current_role()) = 'admin');

create policy report_read on public.facility_reports for select to authenticated
using ((select xiuta_private.current_role()) = 'admin'
  or (reporter_id = (select auth.uid()) and (select xiuta_private.current_role()) in ('student', 'staff')));
create policy report_insert on public.facility_reports for insert to authenticated
with check (
  (select xiuta_private.current_role()) in ('student', 'staff')
  and reporter_id = (select auth.uid()) and status = 'pending'
  and (photo_path is null or photo_path = reporter_id::text || '/' || client_request_id::text || '.jpg')
  and exists (select 1 from public.facility_locations l where l.id = location_id and l.is_active)
  and exists (select 1 from public.facility_rooms r where r.id = room_id and r.is_active)
  and exists (select 1 from public.facility_categories c where c.id = category_id and c.is_active)
);
create policy history_read on public.report_status_history for select to authenticated
using (exists (select 1 from public.facility_reports r where r.id = report_id));
create policy notification_read on public.notifications for select to authenticated
using (user_id = (select auth.uid()) and (select xiuta_private.current_role()) is not null);
create policy notification_update on public.notifications for update to authenticated
using (user_id = (select auth.uid()) and (select xiuta_private.current_role()) is not null)
with check (user_id = (select auth.uid()));

create function public.admin_transition_report(
  target_id uuid, next_status public.report_status, remark text default null
) returns public.facility_reports
language plpgsql security definer set search_path = ''
as $$
declare
  current_report public.facility_reports;
  updated_report public.facility_reports;
  message text := nullif(btrim(remark), '');
begin
  if xiuta_private.current_role() is distinct from 'admin'::public.account_role then
    raise exception 'Admin access required' using errcode = '42501';
  end if;
  select * into strict current_report from public.facility_reports
  where id = target_id for update;
  if next_status is null or not (
    (current_report.status = 'pending' and next_status in ('in_progress', 'rejected'))
    or (current_report.status = 'in_progress' and next_status in ('completed', 'rejected'))
  ) then
    raise exception 'Invalid report status transition' using errcode = '22023';
  end if;
  if next_status = 'rejected' and message is null then
    raise exception 'Rejection reason required' using errcode = '22023';
  end if;
  update public.facility_reports set status = next_status, admin_remark = message,
    rejection_reason = case when next_status = 'rejected' then message end,
    completed_at = case when next_status = 'completed' then now() end, updated_at = now()
  where id = target_id returning * into updated_report;
  insert into public.report_status_history (report_id, changed_by, old_status, new_status, remark)
  values (target_id, auth.uid(), current_report.status, next_status, message);
  insert into public.notifications (user_id, report_id, title, body)
  values (current_report.reporter_id, target_id, 'Report ' || current_report.report_code,
    case next_status when 'in_progress' then 'In Progress' when 'completed' then 'Completed'
      when 'rejected' then 'Rejected' else 'Pending' end || coalesce(': ' || message, ''));
  return updated_report;
end
$$;
revoke all on function public.admin_transition_report(uuid, public.report_status, text) from public;
grant execute on function public.admin_transition_report(uuid, public.report_status, text) to authenticated;

create function public.admin_set_account_active(target_id uuid, active boolean)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if xiuta_private.current_role() is distinct from 'admin'::public.account_role then
    raise exception 'Admin access required' using errcode = '42501';
  end if;
  update public.profiles set is_active = active where id = target_id and role in ('student', 'staff');
  if not found then raise exception 'Student or staff account required'; end if;
end
$$;
revoke all on function public.admin_set_account_active(uuid, boolean) from public;
grant execute on function public.admin_set_account_active(uuid, boolean) to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('report-photos', 'report-photos', false, 5242880, array['image/jpeg']);

create policy report_photo_upload on storage.objects for insert to authenticated
with check (bucket_id = 'report-photos'
  and (select xiuta_private.current_role()) in ('student', 'staff')
  and name ~ ('^' || (select auth.uid())::text || '/[0-9a-f-]{36}[.]jpg$'));

create policy report_photo_read on storage.objects for select to authenticated
using (bucket_id = 'report-photos'
  and exists (select 1 from public.facility_reports r where r.photo_path = name));
