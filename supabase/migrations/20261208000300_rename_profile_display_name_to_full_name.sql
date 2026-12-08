do $$
begin
  if exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'profiles'
      and column_name = 'display_name'
  ) and not exists (
    select 1 from information_schema.columns
    where table_schema = 'public'
      and table_name = 'profiles'
      and column_name = 'full_name'
  ) then
    alter table public.profiles rename column display_name to full_name;
  end if;
end
$$;

alter table public.profiles
  drop constraint if exists profile_name_length,
  add constraint profile_name_length
    check (char_length(btrim(full_name)) between 1 and 120);

create or replace function public.admin_search_accounts(
  query_text text default '',
  filter_role public.account_role default null,
  page_start integer default 0
) returns setof public.profiles
language plpgsql stable security invoker set search_path = ''
as $$
begin
  if xiuta_private.current_role() is distinct from 'admin'::public.account_role then
    raise exception 'Admin access required' using errcode = '42501';
  end if;
  return query select p.* from public.profiles p
  where p.role in ('student', 'staff')
    and (filter_role is null or p.role = filter_role)
    and (strpos(lower(p.full_name), lower(coalesce(query_text, ''))) > 0
      or strpos(lower(p.email), lower(coalesce(query_text, ''))) > 0
      or strpos(lower(p.institutional_id), lower(coalesce(query_text, ''))) > 0)
  order by lower(p.full_name), p.id
  limit 30 offset greatest(page_start, 0);
end
$$;

create or replace function public.admin_edit_account(
  target_id uuid,
  new_name text,
  new_faculty text,
  new_programme text,
  new_phone text
) returns public.profiles
language plpgsql security definer set search_path = ''
as $$
declare revised public.profiles;
begin
  if xiuta_private.current_role() is distinct from 'admin'::public.account_role then
    raise exception 'Admin access required' using errcode = '42501';
  end if;
  update public.profiles set full_name = btrim(new_name),
    faculty = nullif(btrim(new_faculty), ''), phone = nullif(btrim(new_phone), ''),
    programme = case when role = 'student' then nullif(btrim(new_programme), '') end
  where id = target_id and role in ('student', 'staff') returning * into revised;
  if not found then raise exception 'Student or staff account required'; end if;
  return revised;
end
$$;
