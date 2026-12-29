# Find My Vehicle — Privacy Policy (Draft)

> **Draft Notice:** Review with a qualified lawyer before publishing to Google Play Store. Replace bracketed contact details with your real business information.

**Last updated:** 2026-12-29

## 1. Who We Are
**Find My Vehicle** (`[Legal Entity / Owner Name]`, contact: `[support email]`) provides vehicle tracking, safety alerts, and car ownership reminders for vehicle owners in India.

## 2. Information We Collect
- **Account data:** Email address, optional full name, city, language (`en`/`ta`), and theme preference.
- **Vehicle data:** Car name, registration number, make/model, fuel type, mileage (km/L), optional parking note, and linked GPS tracker IMEI.
- **Location & trip data:** GPS coordinates, speed, heading, ignition status (only if sent by your GPS tracker), timestamps, and computed trip routes.
- **Safety & alerts:** Geofences you define, alert history, and trusted family contacts you invite.
- **Ownership logs:** Fuel fill-up entries, documents/renewal dates you enter (RC, FC, Insurance, PUC), and maintenance reminders.
- **Device tokens:** Firebase Cloud Messaging (FCM) push token to deliver alerts you enable.
- **Support requests:** Tickets you submit through the in-app Help form.

We **do not** sell your personal data, share your location with advertisers, or make marketing calls.

## 3. Trusted Family Contact Privacy
Trusted family contacts receive **only**:
- The alert message for an event type you enabled, and
- The **single location snapshot** captured when that alert occurred.

Trusted contacts can **never** view continuous live tracking, location history, trip history, documents, or vehicle controls. Invites take effect only after the recipient explicitly accepts.

## 4. How We Protect Your Data
- All network traffic in release builds uses **HTTPS** only.
- Passwords and sign-in tokens are managed by **Supabase Auth** with asymmetric JWT signing keys (JWKS).
- **Row Level Security (RLS)** is enabled on every database table so owners can access only their own vehicles.
- Server logs redact personal data, tokens, and activation codes.

## 5. Your Rights (Access, Export & Deletion)
- **Export:** You can export your account and vehicle records as JSON from **Profile → Export My Data**.
- **Delete:** You can permanently delete your account and associated vehicle/trip/alert records from **Profile → Delete Account**. (Aggregated non-personal operational logs may be retained briefly for security/abuse prevention.)

## 6. Data Retention & Backups
Encrypted database backups follow your Supabase plan's retention schedule. See `database/backup_plan.md`.
