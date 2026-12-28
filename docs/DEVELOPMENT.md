# MyWes development guide

Setup, architecture, and local verification for contributors. For a product overview, see the [README](../README.md).

## Run locally

1. Install Xcode with an iOS 26.5 or newer simulator. Current verification uses Xcode 27.2. Open `MyWes/MyWes.xcodeproj` and select the MyWes scheme.
2. Copy `MyWes/Config/Secrets.example.xcconfig` to `MyWes/Config/Secrets.xcconfig` (ignored by Git).
3. Set `SUPABASE_URL` and `SUPABASE_ANON_KEY` to your project's HTTPS URL and **publishable/anon** key. In xcconfig files write the URL as `https:/$()/PROJECT.supabase.co` so `//` is not parsed as a comment. Do not put a service-role key, `sb_secret_` key, Google client secret, or database password in the app.
4. Apply `supabase/migrations` in filename order to your own Supabase project. For an existing project, inspect its migration history and apply only missing migrations. Never reset a hosted database to set up the app. `supabase/seed.sql` is sample catalog content, not a live event feed.
5. In Supabase Authentication → Providers enable Google with the Google OAuth web client. Register the Supabase callback URL shown in that dashboard in Google Cloud. Keep the OAuth client secret on Supabase only.
6. In Authentication → URL Configuration allow the exact redirect `mywes://auth-callback`.
7. In Authentication → Hooks enable **Before User Created** with `public.hook_restrict_wesleyan_email`. The SQL function existing in the database does not enable the hosted hook automatically. Keep anonymous sign-in disabled and disable Email/password signup for this Google-only app.
8. Run the app and sign in with an `@wesleyan.edu` Google account. Workspace administrator restrictions may require approval from Wesleyan; do not bypass them. Supabase persists the session in Keychain.

## Architecture and data

`AppSession` owns authentication, profile, engagement state, `CampusCatalog`, and `CommunityStore`. Views use the existing SwiftUI design system and async Supabase services. RLS controls access even when requests are made outside the app.

- Catalog: authenticated read-only events and organizations; maintain actual campus records through trusted backend tooling.
- Engagement: each student can read/write only their own follows and event saves. Writes are optimistic, roll back on failure, and serialize per item.
- Profile: students can read their own profile and update only editable profile columns. Auth identity is provisioned on the server.
- AskWes: authenticated campus readership, database-assigned authorship, student-authored questions and answers, author-only deletion. No public profile or email lookup. List/detail requests show up to 100 records; title search queries the server and returns up to 100 matches. Voting, attachments, notifications, and moderation tooling are not implemented.
- Dining: authenticated read-only schedules for Usdan Marketplace, Summerfields, and Usdan Café. Initial regular semester hours were checked against [Wesleyan's official hours](https://www.wesleyan.edu/dining/Hours%20of%20Operation.html) and [location information](https://www.wesleyan.edu/dining/placestoeat.html) on November 7, 2026. The app calculates **scheduled** open status in Eastern Time, including overnight service. This is not a real-time availability feed. Break exceptions must be checked on the official site. Schedules expire November 20, 2026; after expiry the app asks users to check official hours. A trusted maintainer must reverify schedules and advance validity dates. No fabricated ratings, stock food photos, or occupancy.

## Checks

Build with local simulator signing (required for live Keychain/PKCE login checks):

```sh
xcodebuild -project MyWes/MyWes.xcodeproj -scheme MyWes -sdk iphonesimulator -configuration Debug -derivedDataPath /tmp/MyWesMVPDerivedData CODE_SIGN_IDENTITY=- CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES build
```

Dining shows native daily menus. The app downloads each location's public Bon Appétit page (`https://wesleyan.cafebonappetit.com/cafe/<menu_slug>/<YYYY-MM-DD>/`) and parses the `Bamco.menu_items` and `Bamco.dayparts` data embedded in it (`Models/DiningMenu.swift`, `Services/DiningMenuService.swift`). Menus are cached for 30 minutes per location and day. The official page stays one tap away as a fallback.

Students can rate dishes (1–5 stars) and add one photo per dish on the day it's served (`Models/DishFeedback.swift`, `Services/DishStore.swift`, `202612290001_dish_ratings_photos.sql`). Bon Appétit gives the same dish different ids on different days, so ratings follow the location plus a normalized dish name (`DishKey`). `dish_summaries` returns averages and the caller's own stars; nobody can read another student's rating. Photos live in the private `dish-photos` bucket and are resized with metadata removed before upload. A reported photo disappears for the reporter at once and for everyone after three reports. To review hidden photos, look for `hidden = true` in `dish_photos`, then set it to false or delete the row and its file. Dishes without a photo show an emoji drawing, never a stock picture. Until the migration is applied, menus work normally with no rating controls.

Dish ratings, keys, and drawings (pass saved Bon Appétit HTML files to also check real dish names):

```sh
swiftc -module-cache-path /tmp/mywes-swift-module-cache MyWes/MyWes/Models/CampusContent.swift MyWes/MyWes/Models/DiningMenu.swift MyWes/MyWes/Models/DiningSpecials.swift MyWes/MyWes/Models/DishFeedback.swift Tests/DishFeedbackTests.swift -o /tmp/mywes-dish-tests
/tmp/mywes-dish-tests
```

Independent locations (`operator = 'independent'`) are not run by Bon Appétit, so no structured menus exist for them. WesWings and Red & Black Café post daily specials as photos on weswings.com. The app reads that site's public WordPress posts API (`Models/DiningSpecials.swift`) and shows each recent post's title, time and photo, labeled as posted photos and never as parsed menu items. Every other independent location shows "Menu data isn't available in MyWes", plus `menu_url` when an official page exists. Locations with no verifiable hours have `hours_published = false`, and the app never claims they are open or closed.

Specials parser (pass a saved posts response to also check real data):

```sh
swiftc -module-cache-path /tmp/mywes-swift-module-cache MyWes/MyWes/Models/CampusContent.swift MyWes/MyWes/Models/DiningMenu.swift MyWes/MyWes/Models/DiningSpecials.swift Tests/DiningSpecialsTests.swift -o /tmp/mywes-specials-tests
/tmp/mywes-specials-tests
```

Hours live in `dining_locations`. `weekly_hours` holds the regular week; `special_hours` maps campus dates (`"2026-11-26": []`) to replacement hours for breaks and holidays. Each semester, update both and move `valid_through` forward in a new migration. Once `valid_through` passes, the app stops claiming a location is open. The current schedule covers winter break 2026–27 and spring hours through March 4, 2027; WesWings and Red & Black Café are confirmed only through January 17, 2027.

`manual_menus` holds hand-entered menus for services Bon Appétit doesn’t publish, such as Summerfields late night. The format is described in `202611180001_manual_menus.sql`.

Menu parser (synthetic page; pass saved Bon Appétit HTML files to also check real pages):

```sh
swiftc -module-cache-path /tmp/mywes-swift-module-cache MyWes/MyWes/Models/CampusContent.swift MyWes/MyWes/Models/DiningMenu.swift MyWes/MyWes/Models/DiningSpecials.swift Tests/DiningMenuTests.swift -o /tmp/mywes-menu-tests
/tmp/mywes-menu-tests
```

Dining logic (actual production models):

```sh
swiftc -module-cache-path /tmp/mywes-swift-module-cache MyWes/MyWes/Models/CampusContent.swift MyWes/MyWes/Models/DiningMenu.swift MyWes/MyWes/Models/DiningSpecials.swift Tests/DiningTests.swift -o /tmp/mywes-dining-tests
/tmp/mywes-dining-tests
```

Database response/request formats (actual production wire models):

```sh
swiftc -module-cache-path /tmp/mywes-swift-module-cache MyWes/MyWes/Models/DatabaseRecords.swift MyWes/MyWes/Models/CampusContent.swift MyWes/MyWes/Models/DiningMenu.swift MyWes/MyWes/Models/DiningSpecials.swift Tests/DatabaseCodingTests.swift -o /tmp/mywes-coding-tests
/tmp/mywes-coding-tests
```

Authentication error classification:

```sh
swiftc -module-cache-path /tmp/mywes-swift-module-cache MyWes/MyWes/Models/AuthFailureMessage.swift Tests/AuthFailureTests.swift -o /tmp/mywes-auth-failure-tests
/tmp/mywes-auth-failure-tests
```

Database migrations and permissions (isolated PostgreSQL via PGlite):

```sh
npm install --prefix Tests
npm test --prefix Tests
```

These tests create synthetic Auth roles/users in a temporary database, apply all migrations, and exercise access as two different students and an anonymous user. They do not prove hosted OAuth, dashboard settings, or iPhone behavior. See the manual checks in [verification notes](VERIFICATION.md).

## Campus events sync

Events and hosts come from the public Wesleyan calendar (`events.wesleyan.edu`, LiveWhale JSON). The `sync-campus-events` Edge Function fetches the next 8 weeks and calls `public.sync_campus_events(payload)`, which only the service role can run. The function upserts hosts and events, removes events that left the feed, and deletes synced events that ended more than 14 days ago. Rows entered by hand (`external_source` null) are never changed.

One-time setup against the hosted project:

```sh
supabase db push
supabase secrets set CALENDAR_SYNC_SECRET="$(openssl rand -hex 32)"
supabase functions deploy sync-campus-events --no-verify-jwt
curl -X POST "https://<project-ref>.supabase.co/functions/v1/sync-campus-events" -H "x-sync-secret: <secret>"
```

The first sync should report about 200+ events. For hourly runs, enable the `pg_cron` and `pg_net` extensions (Dashboard → Database → Extensions), then run this in the SQL editor:

```sql
select cron.schedule('sync-campus-events', '17 * * * *', $$
  select net.http_post(
    url := 'https://<project-ref>.supabase.co/functions/v1/sync-campus-events',
    headers := jsonb_build_object('x-sync-secret', '<secret>'),
    timeout_milliseconds := 60000)
$$);
```

Transform checks (Node 22.18+ runs the TypeScript module directly):

```sh
node Tests/calendar.test.mjs
```

## Repository hygiene

`Secrets.xcconfig`, Xcode user state, Supabase CLI local state, and `.local-assets/` are ignored. The local design handoff is preserved in `.local-assets/design_handoff_wesiq 2/`, outside the app target; it is not part of the repository or app bundle. No license grant has been selected yet. Visibility changes and pushes require the owner's approval.
