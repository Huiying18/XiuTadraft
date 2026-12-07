insert into public.facility_locations (name, code)
values ('Block A', 'A'), ('Block B', 'B'), ('DK', 'DK'), ('Sports Facilities', 'SPORT')
on conflict (code) do nothing;

insert into public.facility_rooms (location_id, name, code)
select l.id, r.room, r.room
from (values ('A', 'A101'), ('A', 'A102'), ('B', 'B201'), ('DK', 'DK X'), ('SPORT', 'Gym 1'))
  as r(location, room)
join public.facility_locations l on l.code = r.location
on conflict (location_id, code) do nothing;

insert into public.facility_categories (name)
values ('Air Conditioner'), ('Projector'), ('Broken Chair'),
  ('Water Leakage'), ('Damaged Table'), ('Sports Equipment')
on conflict (name) do nothing;
