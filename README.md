# TRACK — Multi-company Delivery Platform

Flutter Android app with Supabase Auth/Postgres/Realtime and a Railway HTTPS gateway.

## Login model
- There is no public account-registration screen in the app.
- The first platform administrator is bootstrapped once through Supabase Dashboard (see below).
- Platform administrators create staff accounts from inside TRACK using a username and password.
- Staff roles supported by the account-creation screen: dispatcher (employee) and courier (delivery driver).
- Each staff account must be assigned to an active delivery company.
- Usernames are converted internally to synthetic Supabase Auth emails ending in `@users.track.invalid`; staff only use their username and password.

## Railway environment variables
Configure these in Railway for the `backend` service:
- `SUPABASE_URL`: the Supabase project URL.
- `SUPABASE_PUBLISHABLE_KEY`: the project's publishable key; used to validate the signed-in administrator.
- `SUPABASE_SERVICE_ROLE_KEY`: the legacy service_role key, stored only as a Railway secret. Never put it in Flutter or GitHub source.

Railway Root Directory: `/backend`. Start command: `npm start`. Railway provides `PORT`.

## One-time first administrator setup
1. In Supabase Dashboard > Authentication > Users, add the initial admin with email `admin@users.track.invalid`, set a strong password, and confirm the user.
2. Open `supabase/bootstrap_first_admin.sql` in SQL Editor and run it.
3. Sign in to TRACK using username `admin` and the password you just set.
4. Create/activate at least one delivery company before creating staff accounts.

This manual bootstrap is deliberately separate from public app registration. Ordinary users cannot grant themselves platform-admin access.

## Build Android APK
GitHub Actions builds the APK on pushes to `main`. It uses:
- `SUPABASE_URL=https://track-production-73dff5e9.up.railway.app`
- `SUPABASE_PUBLISHABLE_KEY` as a Flutter build define.

Never place the Supabase service role key in the app or build workflow.

## Security notes
- The Railway `POST /admin/users` endpoint verifies the caller's Supabase session and checks `is_track_platform_admin()` before using the service role key.
- User creation is restricted to `dispatcher` and `courier`, and the new user is assigned to the selected active company.
- The Railway health endpoint is `/health`.
