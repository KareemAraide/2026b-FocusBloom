# FocusBloom

FocusBloom is a Flutter Android productivity app for planning tasks, running focus
sessions, reducing distractions, and building long-term focus habits with social
accountability and virtual rewards.

The app was developed for:

[02360272 - Project in Android Development](https://webcourse.cs.technion.ac.il/02360271/Spring2026/)  
[The Taub Faculty of Computer Science](https://www.cs.technion.ac.il/)  
[Technion - Israel Institute of Technology](https://www.technion.ac.il/)

Supervisor:

- [Reem Seh](https://github.com/reemseh123)

Team members:

- [Kareeem Araide](https://github.com/KareemAraide)
- [Yasmin Heno](https://github.com/yasminheno)
- [Bayan Kheir](https://github.com/bkillercode)

## Public Pages

FocusBloom has a Firebase Hosting site used for Google Play and public policy
pages:

- Main site: <https://focusbloom-236272-2026b.web.app/>
- Privacy policy: <https://focusbloom-236272-2026b.web.app/privacy-policy>
- Account deletion: <https://focusbloom-236272-2026b.web.app/account-deletion>
- Accessibility Service prominent disclosure: <https://focusbloom-236272-2026b.web.app/prominent-disclosure>
- Accessibility disclosure video: <https://focusbloom-236272-2026b.web.app/videos/focusbloom-accessibility-disclosure.webm>

## Product Overview

FocusBloom combines task management, timers, app blocking, AI-assisted planning,
friend profiles, shared focus sessions, and avatar customization in one workflow.
It is designed for students and productivity-focused users who want a calmer way
to plan, start, and finish work.

The main loop is:

1. Create or generate tasks.
2. Organize tasks by schedule, category, and deadline.
3. Start a solo or shared focus session.
4. Use Focus Mode to reduce distractions.
5. Earn gold, life momentum, XP, and avatar feedback.
6. Review progress through history, profile stats, friends, and shared sessions.

## Key Features

### Task Planning

- Home task feed with search, progress, deadlines, and quick start actions.
- Calendar month view with per-day task navigation.
- Dedicated task editor screen for creating and editing task details.
- Categories, work duration, schedule, deadline, and task description support.
- Shared task-row widgets reused across Home, Calendar, and related screens.

### Timers and Focus Mode

- Standalone and task-linked focus timers.
- Pause, resume, stop, and complete flows.
- Focus Mode defaults per task/session.
- Optional strict app blocking through Android Accessibility Service.
- DND support where allowed by the device and permissions.
- In-app Accessibility Service prominent disclosure before opening Android
  Accessibility settings.

### Shared Focus Sessions

- Invite friends to shared tasks.
- Accept, decline, resend, remove, and edit shared partners according to
  ownership/edit permissions.
- Full-screen shared lobby with participant readiness and presence.
- Start with everyone or start with ready participants.
- Firestore/Realtime Database backed live shared timer state.
- Synced pause, resume, stop, completion, and late rejoin behavior.
- Per-user rewards and penalties based on each user's actual participation time.

### Friends, Profiles, and Privacy

- Friends tab with friend search and email-based friend requests.
- In-app notifications for friend and shared-session activity.
- Friend profile pages with Profile and Shared Sessions tabs.
- Shared-session history and total shared focus time.
- Privacy controls for profile details, life/gold, and owned avatars/skins.
- Friend profile UI reuses the same profile summary components as the user's
  own profile where possible.

### AI Planning

- Optional Plan with AI flow.
- Chat-style clarification for vague goals.
- Generated task drafts with suggested titles, descriptions, durations,
  categories, and schedules.
- User review before applying generated tasks.
- Firebase Cloud Functions backend with rate limits and schema validation.

### Rewards, Life, and Avatars

- Gold economy for shop purchases.
- Life momentum economy that affects reward and penalty strength.
- Level and XP progress displayed in the profile.
- Original anime-style avatar system prepared for Google Play publishing.
- Avatar skin packages with state-specific images:
  - idle
  - focused
  - celebrating
  - sad
- Shop and owned-skin flows for browsing and previewing available skins.

### Account and Settings

- Email/password sign up, email verification, login, and password reset.
- Google Sign-In and Google account linking.
- Account deletion flow with verification.
- Name, email, password, theme, color, focus defaults, privacy, and profile
  settings.
- History moved into settings/profile flow so the main navigation stays focused.

## Architecture

The app uses a feature-first Flutter structure:

```text
apps/focusbloom_app/lib/
  app/                 App root and theme bootstrap
  features/            Product feature modules
  shared/              Shared models, services, state, widgets, navigation
```

Important feature modules:

```text
features/auth
features/home
features/calendar
features/timer
features/shared_sessions
features/friends
features/notifications
features/profile
features/settings
features/shop
features/history
features/ai_planner
```

Backend and deployment files:

```text
functions/             Firebase Cloud Functions for AI planning
firestore.rules        Firestore security rules
database.rules.json    Realtime Database rules for live shared sessions
hosting/               Firebase Hosting public pages
firebase.json          Firebase project configuration
```

Assets:

```text
apps/focusbloom_app/assets/branding/
apps/focusbloom_app/assets/avatars/orion/default/
apps/focusbloom_app/assets/avatars/orion/project_orion/
apps/focusbloom_app/assets/avatars/orion/moon_bunny/
apps/focusbloom_app/assets/avatars/orion/kairo/
docs/play-store/
```

## Technology Stack

- Flutter / Dart
- Firebase Authentication
- Cloud Firestore
- Firebase Realtime Database
- Firebase Cloud Functions
- Firebase Hosting
- Google Sign-In
- Android Accessibility Service for optional Focus Mode app blocking
- Android release signing for Google Play

## Firebase Data Model

At a high level, FocusBloom stores:

- private user documents and subcollections under `users/{uid}`
- public profile summaries under `publicUserProfiles/{uid}`
- friend request and friend records
- shared task invites and participant statuses
- live shared timer documents in Realtime Database
- settings, privacy preferences, history, rewards, and avatar selections

Firestore is used for durable app data. Realtime Database is used where low-latency
shared timer synchronization matters.

## Repository Structure

```text
.
  apps/focusbloom_app/   Flutter Android app
  docs/                  Requirements, legal docs, diagrams, Play assets
  functions/             Firebase Cloud Functions
  hosting/               Public Firebase Hosting pages
  scripts/               Project scripts
  firestore.rules        Firestore security rules
  database.rules.json    Realtime Database security rules
  firebase.json          Firebase configuration
```

## Getting Started

Prerequisites:

- Flutter SDK compatible with Dart `^3.11.5`
- Android Studio or Android SDK command-line tools
- Firebase CLI for deploy tasks
- Access to the project Firebase configuration files
- Release signing files for release builds

Install dependencies:

```bash
cd apps/focusbloom_app
flutter pub get
```

Run in debug mode:

```bash
cd apps/focusbloom_app
flutter run
```

Run tests:

```bash
cd apps/focusbloom_app
flutter test
```

Check Cloud Functions syntax:

```bash
cd functions
npm install
npm run check
```

Deploy Firebase Hosting pages:

```bash
firebase deploy --only hosting --project focusbloom-236272-2026b
```

## Release Build

The Sprint 2 release uses app version `2.0.0+4`.

Build release APK:

```bash
cd apps/focusbloom_app
flutter build apk --release
```

Build release AAB:

```bash
cd apps/focusbloom_app
flutter build appbundle --release
```

Expected outputs:

```text
apps/focusbloom_app/build/app/outputs/flutter-apk/app-release.apk
apps/focusbloom_app/build/app/outputs/bundle/release/app-release.aab
```

Important release rule from the course submission instructions:

- The submitted APK must be the signed release APK, not a debug APK.
- The submitted APK must match the AAB uploaded to Google Play.
- The same signing key from Sprint 1 must be used.
- `release/2.0` is the frozen Sprint 2 submission branch.

Signing files and passwords must not be committed to Git.

## Google Play Readiness

The Google Play production release is prepared as version `2.0.0`.

Completed Play-related items:

- Production release uploaded.
- Country/region configured for Israel.
- Store listing updated.
- App icon, feature graphic, phone screenshots, and tablet screenshots updated.
- Copyright-sensitive avatars replaced with original avatar assets.
- Privacy policy hosted and linked.
- Account deletion page hosted and linked.
- Data safety questionnaire updated.
- Reviewer sign-in details updated.
- Accessibility Service declaration completed.
- Prominent disclosure video hosted and linked.

Play Store assets are kept under:

```text
docs/play-store/
```

Public legal/policy documents are maintained in both Markdown and hosted HTML:

```text
docs/privacy-policy.md
docs/terms-of-service.md
docs/copyright-notice.md
hosting/privacy-policy/index.html
hosting/account-deletion/index.html
hosting/prominent-disclosure/index.html
```

## Git Workflow

The team follows the conventions in [`docs/conventions.md`](docs/conventions.md).

Main branches:

- `main` - stable baseline
- `develop` - active development integration
- `release/1.0` - frozen Sprint 1 branch
- `release/2.0` - frozen Sprint 2 branch

Feature work uses a two-level branch hierarchy:

```text
feature/<feature-area>/main
feature/<feature-area>/<issue-number>-<short-slug>
```

Merge path:

```text
issue branch -> feature/<feature-area>/main -> develop -> release/2.0
```

Commit messages should mention the issue number:

```text
Issue #127: implement shared focus lobby and synced timer
```

Issue conventions:

- User Story issues use GitHub issue type `Feature`.
- Implementation issues use GitHub issue type `Task`.
- Every issue must have a type, milestone, project value, and required metadata.
- Implementation issues must have exactly one linked Development branch.
- Implementation issues must include a final comment ending with `Time spent:`.
- Current project values are `Sprint 1`, `Sprint 2`, and `Nice to have`.

## Documentation

Important project documents:

- [`docs/conventions.md`](docs/conventions.md) - team conventions
- [`docs/requirements/user-stories.md`](docs/requirements/user-stories.md) - user stories
- [`docs/requirements/workflow.md`](docs/requirements/workflow.md) - workflow notes
- [`docs/privacy-policy.md`](docs/privacy-policy.md) - privacy policy source
- [`docs/terms-of-service.md`](docs/terms-of-service.md) - terms of service
- [`docs/copyright-notice.md`](docs/copyright-notice.md) - copyright notice
- [`docs/diagrams/workflow/focusbloom-workflow.png`](docs/diagrams/workflow/focusbloom-workflow.png) - workflow diagram

Sprint 2 submission materials:

- [`docs/assignments/Sprint 2 Submission/presentation/FocusBloom_Sprint2.pptx`](<docs/assignments/Sprint 2 Submission/presentation/FocusBloom_Sprint2.pptx>) - final presentation
- [`docs/assignments/Sprint 2 Submission/poster/FocusBloom_Poster.pptx`](<docs/assignments/Sprint 2 Submission/poster/FocusBloom_Poster.pptx>) - project poster
- [`docs/assignments/Sprint 2 Submission/README.md`](<docs/assignments/Sprint 2 Submission/README.md>) - submission material index

## Testing

The repository includes focused unit and widget tests for:

- routing
- password validation
- task models
- settings models and stores
- avatar catalog and shop catalog
- life momentum reward calculations
- task ordering and formatting
- connectivity, gold, life, and settings state stores
- Google authentication service behavior

Run all Flutter tests with:

```bash
cd apps/focusbloom_app
flutter test
```

Manual release testing should cover:

- email sign up, verification, login, logout, and account deletion
- Google Sign-In and linking
- task creation/editing/deletion
- solo timer reward and penalty behavior
- shared task invites, lobby, synced timer, pause/resume/stop, and rejoin
- Focus Mode and strict app blocking
- friends, notifications, friend profiles, and privacy settings
- shop, avatar/skin selection, and profile display
- light/dark theme and different device sizes

## Security and Privacy

- Firebase rules restrict private user data to the owning user.
- Public profile data is separated from private account data.
- Shared-session records are readable only by authenticated participants.
- Account deletion is supported in-app.
- Focus Mode app blocking uses Android Accessibility Service only after an
  in-app prominent disclosure and user consent.
- Accessibility is used for app blocking behavior only; it is not used to read
  messages, passwords, payment information, or unrelated screen text.
- Secrets, keystores, local Firebase cache files, build artifacts, APKs, and AABs
  must not be committed.

## Course Submission Notes

Sprint 2 final submission requirements from the course material:

- app version must follow the `2.x.x` format
- signed production release must use the same key as Sprint 1
- legal documents and Play Console links must be current
- final release APK must be submitted to the course website
- production release must be uploaded to Google Play
- `release/2.0` must be created from the final development state and frozen
- the final presentation should include new features, bug fixes, and a recorded
  physical-device production demo
