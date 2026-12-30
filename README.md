<div align="center">

# MyWes

### Your campus, all in one place.

Campus life, connected—from dining and events to resources and advice.

**Swift · SwiftUI · Supabase · PostgreSQL · Google OAuth**

[Screenshots](#screenshots) · [Product vision](#product-vision) · [Engineering](#engineering) · [Project status](#project-status) · [Run locally](#run-locally)

</div>

---

**MyWes** is an iOS campus app that brings dining menus and hours, campus events, and student organizations into one place. Its community forum, **AskWes**, lets students ask questions about choosing a major, planning their future, and navigating life at Wesleyan while sharing advice and experiences.

## Screenshots

| Home | Dining | Events |
| :---: | :---: | :---: |
| ![MyWes Home screen with upcoming events, dining hours, and AskWes](docs/screenshots/home.png) | ![Usdan Marketplace brunch menu](docs/screenshots/dining.png) | ![FluteFest Concert event page](docs/screenshots/event.png) |

## Product vision

MyWes is being built as one place to navigate Wesleyan—from deciding where to eat and finding something to do, to getting advice on decisions that shape life during and after college. The experiences below describe the intended product.

| Experience | What MyWes is designed to offer |
| --- | --- |
| **Dining** | Find campus dining locations, see what each one is serving today, check hours before heading out, and see how other students rated a dish. |
| **Events & organizations** | Discover what is happening on campus, find communities around your interests, save events, and follow organizations you care about. |
| **Wesleyan resources** | Find working hours for resources across Wes, so students can plan around when services are available. The goal is campus-wide coverage beyond dining. |
| **AskWes** | Ask meaningful questions about majors, academic choices, future plans, and everyday campus life. Connect with upperclassmen and, as alumni access is developed, graduates who can share experience beyond Wesleyan. |
| **Your campus, personalized** | Keep saved events, followed organizations, and interests together to make campus life easier to navigate. |

## Engineering

Built in **Swift** and **SwiftUI**, with **Supabase Auth** and **PostgreSQL** supporting persistent campus and student data.

- **Shared application state:** `AppSession` coordinates authentication, profile, catalog, and community services using Swift Observation and asynchronous data access.
- **Responsive engagement:** saves and follows update optimistically, roll back on failure, and serialize changes per item to avoid conflicting writes.
- **Database-enforced access:** PostgreSQL row-level security protects student-owned saves, follows, profiles, and Q&A writes. The database assigns Q&A authorship; students can delete only their own contributions.
- **Secure authentication:** Google OAuth uses PKCE and Keychain-backed session storage. Provider secrets stay on the backend; the app uses a publishable/anon key.
- **Time-aware dining:** schedule calculations handle Eastern Time, overnight service, breaks and holidays, and expiration dates so outdated schedules do not claim a location is open.
- **Native menus:** the app reads each location's public Bon Appétit page and shows the day's dishes by meal and station, with the official page one tap away.
- **Campus events sync:** a Supabase Edge Function imports hosts and the next eight weeks of events from the public [Wesleyan calendar](https://events.wesleyan.edu).
- **Private ratings, reportable photos:** students see dish averages and their own stars, never another student's rating. Photos have their metadata removed before upload, and are hidden for everyone after three reports.

## Project status

**Working iOS MVP · Source available · In active development**

The current code includes:

- **Dining:** 13 campus and nearby locations, with hours where they can be verified and native daily menus where Bon Appétit publishes them. WesWings and Red & Black Café show their posted daily specials. Other independent spots clearly say when menu data isn't available.
- **Dish ratings and photos:** rate a dish from one to five stars and add a photo on the day it's served.
- **Events and organizations:** browse upcoming events by day, search, save events, and follow organizations.
- **AskWes:** ask, answer, and search questions.
- **Account:** Google sign-in for Wesleyan accounts and profile editing.

Hours for campus resources beyond dining and alumni participation are planned. Live events appear once the calendar sync is deployed to the Supabase project; `supabase/seed.sql` contains made-up sample events for development only.

MyWes is available to build from source and is not yet distributed through the App Store or TestFlight. Hosted Google sign-in currently requires an approved Wesleyan test account while OAuth remains in Testing.

### Validation

- **Automated checks:** **90 database permission and persistence assertions** in isolated PostgreSQL, plus tests for menu, specials, and calendar parsing, dish ratings, dining hours, data serialization, and authentication errors.
- **Live backend checks (November 7, 2026):** Google login, session restoration, event and organization browsing, saves and follows across app restarts, Q&A posting, search, and deletion, profile saving, and dining schedules, exercised in the iOS simulator against hosted Supabase.

The live checks predate native menus, dish ratings, the calendar sync, and the current design, which still need a full pass on a device. The November results and test boundaries are in the [verification notes](docs/VERIFICATION.md); commands are in the [development guide](docs/DEVELOPMENT.md).

## Run locally

1. Open `MyWes/MyWes.xcodeproj` in Xcode and select the **MyWes** scheme. The project currently targets **iOS 26.5**.
2. Copy `MyWes/Config/Secrets.example.xcconfig` to `MyWes/Config/Secrets.xcconfig` and supply your Supabase URL and publishable/anon key.
3. Apply the included database migrations to your own Supabase project, configure Google OAuth and the Wesleyan email hook, and allow the `mywes://auth-callback` redirect.
4. Build and run on a compatible simulator, then sign in with an authorized `@wesleyan.edu` Google account.

The [development guide](docs/DEVELOPMENT.md) includes complete backend setup, secret handling, architecture details, and test commands.

## Author

Built by [Edomias Zerihun](https://github.com/eddy090909).
