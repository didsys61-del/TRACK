# TRACK — Multi-company Delivery Platform

Flutter starter for TRACK, a multi-company delivery platform backed by Supabase.

## Stack
- Flutter / Dart
- Supabase Auth, PostgreSQL, Row Level Security and Realtime
- Supabase Flutter 2.18.3

## Configure and run
Use the Supabase project URL and **publishable** key. Never put a Supabase secret/service-role key in a mobile app.

```bash
flutter create --platforms=android,ios .
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=https://sfvegrfbsugjmnreaofl.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_SUPABASE_PUBLISHABLE_KEY
```

## Included app features
- Email/password registration and sign-in
- Customer delivery creation and live delivery list
- Delivery tracking detail with live courier-coordinate updates
- Delivery-company application form and application status list
- Super Admin screen for reviewing company applications, approving/rejecting applications, and listing companies

## Supabase backend
The connected Supabase project contains seven public tables: profiles, companies, company_members, deliveries, delivery_events, courier_locations, and company_applications. RLS is enabled on all seven. Realtime is enabled for deliveries, delivery_events and courier_locations.

## Bootstrap the first Super Admin
1. Create your normal TRACK account in the app (email/password).
2. Open Supabase Dashboard → SQL Editor.
3. Open `supabase/bootstrap_first_admin.sql`, replace `REPLACE_WITH_YOUR_LOGIN_EMAIL` with the email used for your TRACK account, and run it.
4. Sign out and sign back in, then open the shield/admin icon in TRACK.

This bootstrap step is deliberately manual: ordinary app users must not be able to grant themselves platform-admin privileges. Never share your password, service-role key or secret key.

## Remaining production work
- Company owner/dispatcher/courier management screens
- Courier assignment and courier-side delivery workflow
- Google Maps rendering, geocoding and route/ETA services
- Background GPS capture with Android location permissions and foreground service
- Push notifications (FCM) and notification preferences
- Production testing, Flutter analysis/tests and store signing

## Build verification
Flutter/Dart SDK was not available in the preparation environment. Run `flutter analyze` and `flutter test` before release.
