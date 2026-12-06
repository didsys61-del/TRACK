# TRACK — Railway PostgreSQL Edition

TRACK is a Flutter Android delivery app. Authentication and application data are served by the Railway Node.js API and PostgreSQL.

## Railway backend variables

Set the Railway backend service root directory to `/backend`.

Required variables:
- `DATABASE_URL`: Railway PostgreSQL reference variable. Keep secret.
- `JWT_SECRET`: random secret of at least 32 characters.
- `ADMIN_USERNAME`: initial platform administrator username (3–32 allowed characters).
- `ADMIN_PASSWORD`: initial administrator password (at least 12 characters).

Optional: set `PGSSL=true` only if the selected PostgreSQL endpoint requires TLS. For Railway private networking, leave it unset unless logs indicate otherwise.

On startup, the backend initializes the tables idempotently and creates/updates the platform administrator. Passwords are stored as bcrypt hashes. Never put database URLs, JWT secrets, or admin passwords in GitHub or the APK.

## API endpoints

- `GET /health`: API and database health.
- `POST /api/auth/login`: username/password login.
- `GET /api/auth/me`: current user.
- `POST /api/auth/logout`: logout acknowledgement; Android also deletes its local token.
- `GET /api/companies`: companies visible to the signed-in user.
- `GET /api/deliveries`: deliveries visible to the signed-in user.
- `POST /admin/users`: platform-admin-only staff/courier creation.

The Flutter app stores its session token using Android secure storage and communicates only with the Railway API. Supabase is no longer initialized or included as a Flutter dependency.

## Database

Tables initialized: `users`, `profiles`, `companies`, `company_members`, `deliveries`, `delivery_events`, `courier_locations`, and `company_applications`.

The database starts empty. A platform administrator can add companies from the app, then create staff and courier accounts. Delivery creation is not part of the current app screen set.
