create function public.admin_search_accounts(
  query_text text default '', filter_role public.account_role default null, page_start integer default 0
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
    and (strpos(lower(p.display_name), lower(coalesce(query_text, ''))) > 0
      or strpos(lower(p.email), lower(coalesce(query_text, ''))) > 0
      or strpos(lower(p.institutional_id), lower(coalesce(query_text, ''))) > 0)
  order by lower(p.display_name), p.id
  limit 30 offset greatest(page_start, 0);
end
$$;

create function public.admin_edit_account(
  target_id uuid, new_name text, new_faculty text, new_programme text, new_phone text
) returns public.profiles
language plpgsql security definer set search_path = ''
as $$
declare revised public.profiles;
begin
  if xiuta_private.current_role() is distinct from 'admin'::public.account_role then
    raise exception 'Admin access required' using errcode = '42501';
  end if;
  update public.profiles set display_name = btrim(new_name),
    faculty = nullif(btrim(new_faculty), ''), phone = nullif(btrim(new_phone), ''),
    programme = case when role = 'student' then nullif(btrim(new_programme), '') end
  where id = target_id and role in ('student', 'staff') returning * into revised;
  if not found then raise exception 'Student or staff account required'; end if;
  return revised;
end
$$;

alter table public.profiles
  add constraint profile_name_length check (char_length(btrim(display_name)) between 1 and 120),
  add constraint profile_id_length check (char_length(btrim(institutional_id)) between 1 and 40),
  add constraint profile_faculty_length check (char_length(faculty) <= 120),
  add constraint profile_programme_length check (char_length(programme) <= 120),
  add constraint profile_phone_length check (char_length(phone) <= 32),
  add constraint profile_address_length check (char_length(address) <= 300),
  add constraint profile_birth_date check (date_of_birth <= current_date);

revoke all on function public.admin_search_accounts(text, public.account_role, integer) from public, anon;
revoke all on function public.admin_edit_account(uuid, text, text, text, text) from public, anon;
grant execute on function public.admin_search_accounts(text, public.account_role, integer) to authenticated;
grant execute on function public.admin_edit_account(uuid, text, text, text, text) to authenticated;
