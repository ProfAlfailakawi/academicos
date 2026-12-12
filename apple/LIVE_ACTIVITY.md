# Deadline Live Activity (AcademicOS)

The card on the Lock Screen and in the Dynamic Island that counts down to the nearest deadline in its last seven hours.
It shows a moment, a count, the kind of submission (واجب / مشروع / مناقشة, chosen by the owner of the project) and
«تم الاستلام». It never shows a project title, a course, a name, a grade or a score, and it never changes any academic
record: the project, its submission and its grades are only read. No sound, no speech.

## How it runs

| Piece | Where |
|---|---|
| Shared kit (start/update/end, tokens, retry, views) | `apple/LiveActivityKit/` (copied from Order, `node verify.mjs`) |
| This app's side (key, bodies, hide) | `apple/ios/App/App/Screens/AcademicLiveController.swift` |
| State, words, kinds | `apple/ios/App/Shared/AcademicLive.swift` (app + widget) |
| Views (Lock Screen, island, small family) | `apple/ios/App/AcademicWidgets/AcademicLiveActivity.swift` |
| Rules that build the state on the phone | `AcademicLiveBuild` in `.../Logic/AcademicBriefingBuild.swift` |
| Rules on the server (same moments, window, wording) | `src/server/academic-live.ts` |
| Dispatcher, registrations | `src/server/academic-live-service.ts` |
| Routes | `src/server/routes/academic-live.ts` |
| Wake-up auth, queue, start ledger | `src/server/live-trigger.ts` |
| Cloud Tasks booking | `src/server/live-tasks.ts` |
| Android card | `google/android/.../AcademicLive*.java`, page side `src/native/androidLive.ts` |

### What starts a card
* The app open: `AcademicLive.sync` (from the dashboard's `upcoming`) starts, updates and ends the card.
* The app closed: the server starts it through the push-to-start token seven hours before the deadline, once per device and
  deadline (a ledger document `academicLiveStarts/<hash(device|deadline)>`, created with `create`, so a second instance fails
  with ALREADY_EXISTS). Registering a card, or hiding one, writes the same ledger entry, so a card is never started twice
  and never started again after «إخفاء» or a swipe.
* A card the server started registers its update token with the device key (`/register-device`), which the server gave the
  install when it registered the start token. No page is needed.

### What ends or changes a card
* The person hands the project in: «تم الاستلام» for 15 minutes, then it goes (server push and the phone's own sync).
* The deadline passes: «انتهى الموعد» for 15 minutes, then it goes.
* The deadline is deleted or completed on the server: the card ends at once (the next wake-up reads the store; at most 15
  minutes later, or within seconds when the change went through this server).
* «إخفاء» (Hide) on the card: ends it on this device and unregisters its token. It marks nothing submitted (it used to be
  labelled «سلّمت», which promised a submission it never made).
* Sign-out or another account: `AcademicLive.forget()` ends every card and removes the start token (queued, retried).

### Wake-ups (free tier)
Cloud Run only has CPU while a request is open, so nothing polls. The server books Cloud Tasks (first million operations a
month are free), each one name-deduped: a check when a person's project or submission is saved (one task per ten-second
slot), the moment a deadline enters the window, the deadline itself, and a check every 15 minutes while a card is up.
Registering a card books its heartbeat. Each task is signed with a Google OIDC token by one dedicated service account; the
route accepts nothing else and checks the audience host. A wake request returns 204 at once when a run is already in
progress (only one caller owns the run and waits), runs are spaced 20 seconds per person, at most 40 seconds long, and
anything left over is booked as tasks. Reads per wake: the person's own projects and submissions (capped); a person with no
registered device costs two small queries, and no task is booked for them.

Firestore (`academicos-3991f`) is in a different Google project from Cloud Run (`tebyan-clean-2026-5f13b`), so Eventarc
Firestore triggers cannot be used. The save paths in `db.ts` tell the dispatcher instead (`liveChangeHook`); edits made
outside this server (the console, another service) are picked up by the 15-minute check. Writers that do not notify: an
instructor marking a submission «returned» and project deletion; the card follows at the next heartbeat (at most 15 minutes).

## Optional submission type
`PATCH /api/projects/:id/submission-type {submissionType: "assignment"|"project"|"defense"|null}` by the project's owner. It is
one optional field on the project; nothing else on the record changes, no revision or version is written, and existing
projects stay as they are until their owner chooses. The workspace header has the select.

## Deploy steps (owner)
1. Merge, then deploy the server the usual way.
2. `bash scripts/setup-live-activity-events.sh` once (idempotent; enables Cloud Tasks, creates the queue and the trigger
   service account, grants the minimum roles, and sets `LIVE_WAKE_QUEUE`, `LIVE_WAKE_URL`, `LIVE_TRIGGER_SA`,
   `LIVE_EVENTS_HOSTS` on the container that serves). It reads the service first and uses the active gcloud account; it does
   not change it. Without these variables nothing is booked and the card only follows the open app.
3. Next Apple build number must exceed 2026121102 (release tooling overrides `CURRENT_PROJECT_VERSION`).
4. Android: versionCode 5.

## Tests
* `npm run test:live` (server rules, auth, queue, ledger, dispatcher on an in-memory store with a fake APNs, contract file).
* `cd apple/NativeTests && swift test` (the state, words, dates and the server contract decoded by the app).
* `cd apple/LiveActivityKit && swift test && node verify.mjs`.
* `cd google/android && ./gradlew :app:testDebugUnitTest`.

## Limits that are real
* Android has no push-to-start: its card follows the page (dashboard read on sign-in, every 20 minutes while visible, and on
  the Notifications page) and is not started from the server while the app is closed.
* The card cannot be tested end to end without a device and a real APNs key; the pushes were verified against a fake sender.
* Date-only deadlines fall at the end of the day in the zone the phone reports at registration.
