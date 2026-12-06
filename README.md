# TRACK — Multi-company Delivery Platform

Flutter Android app with Supabase Auth/Postgres/Realtime and a Railway HTTPS gateway.

## Login
- All users sign in with a username and password. No public sign-up screen is provided.
- The first platform administrator is created automatically by the Railway backend from `ADMIN_USERNAME` and `ADMIN_PASSWORD`.
- The administrator creates employee (`dispatcher`) and delivery-driver (`courier`) accounts inside the app, assigning each to an active company.
- Staff use only the username and password supplied by the administrator. Internally, usernames map to synthetic Supabase Auth emails ending in `@users.track.invalid`.
- The initial administrator credentials are read from Railway variables. Changing `ADMIN_PASSWORD` updates that administrator's password on the next backend restart/deploy.

## Railway variables

Set these on the Railway service that runs the `backend` directory:

| Variable | Value |
|---|---|
| `SUPABASE_URL` | `https://sfvegrfbsugjmnreaofl.supabase.co` |
| `SUPABASE_PUBLISHABLE_KEY` | Supabase project's publishable key |
| `SUPABASE_SERVICE_ROLE_KEY` | Supabase legacy service_role key; secret, server-side only |
| `ADMIN_USERNAME` | Initial administrator username (3–32 lowercase letters/numbers/dot/underscore/hyphen) |
| `ADMIN_PASSWORD` | Initial administrator password (at least 12 characters) |

Railway Root Directory: `/backend`. Start command: `npm start`. Railway supplies `PORT` automatically. Do not add an `ADMIN` or `PORT` variable manually.

The backend automatically creates or updates the initial Auth user and grants the platform-admin role during startup. The SQL function `public.bootstrap_track_admin` is restricted to the Supabase `service_role`.

## Initial setup
1. Add the five variables above in Railway (do not share or commit their values).
2. Deploy/redeploy the Railway backend.
3. Wait for the deployment logs to show: `TRACK initial platform administrator is ready`.
4. Sign in to the TRACK app using `ADMIN_USERNAME` and `ADMIN_PASSWORD`.
5. Create/activate a delivery company before creating employee or courier accounts.

## App endpoints and Android build
- Supabase client URL: `https://sfvegrfbsugjmnreaofl.supabase.co`.
- TRACK management API: `https://track-production-73dff5e9.up.railway.app`.
- The APK build passes these as separate Dart defines: `SUPABASE_URL` and `TRACK_API_URL`.
- GitHub Actions builds the APK on pushes to `main` affecting `lib/**`, `pubspec.yaml`, or the workflow file.
- Never put the Supabase service role key in Flutter, the APK, or GitHub source.

## Security
- The Railway `POST /admin/users` endpoint validates the caller's Supabase session and verifies `is_track_platform_admin()` before creating users.
- Only `dispatcher` and `courier` accounts can be created from the app.
- New users are assigned to the selected active company.
- The Railway health endpoint is `/health`.

## Build verification
Flutter/Dart SDK was not available in the preparation environment. Run `flutter analyze` and `flutter test` before release.

## Download the Android APK

1. Open the repository Actions tab on GitHub.
2. Select **Build TRACK Android APK**.
3. Run the workflow from `main`.
4. After the workflow succeeds, open its run and download **TRACK-Android-APK**.

The APK is built in release mode and uses HTTPS for the Supabase/TRACK API. For a new deployment, set these repository settings:

- Variable `SUPABASE_URL`: the public HTTPS URL of the Supabase project.
- Variable `TRACK_API_URL`: the public HTTPS URL of the TRACK gateway.
- Secret `SUPABASE_PUBLISHABLE_KEY`: the Supabase publishable/anon key only.

Never place a Supabase service-role or secret key inside the APK.
