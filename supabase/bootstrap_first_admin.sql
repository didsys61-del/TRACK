-- ONE-TIME bootstrap for the first TRACK platform administrator.
-- In Supabase Dashboard > Authentication > Users, create the initial admin user
-- with email admin@users.track.invalid and a strong password. Then run this SQL.
-- The app login username for that user will be: admin
-- Never put a service_role or secret key in the Flutter app.

do $$
declare
  v_user_id uuid;
begin
  select id into v_user_id
  from auth.users
  where lower(email) = lower('admin@users.track.invalid')
  limit 1;

  if v_user_id is null then
    raise exception 'No Supabase Auth user found for that email. Create the TRACK account first.';
  end if;

  insert into private.platform_admins (user_id)
  values (v_user_id)
  on conflict (user_id) do nothing;
end;
$$;

-- Verify: should return true when run while authenticated as this user via the app RPC.
-- The private.platform_admins table intentionally has no direct client access.
