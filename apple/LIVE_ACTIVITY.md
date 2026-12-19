# Deadline Live Activity (AcademicOS)

The card on the Lock Screen and in the Dynamic Island that counts down to the nearest deadline in its last seven hours.
It shows a moment, a count, the kind of submission (واجب / مشروع / مناقشة, chosen by the owner of the project) and
«تم الاستلام». It never shows a project title, a course, a name, a grade or a score, and it never changes any academic
record: the project, its submission and its grades are only read. No speech. Since phase 9 the card has two kinds and one
decisive moment (see «Phase 9: the calm charter» below); everything above that section is still true unless that section says
otherwise.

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
4. Android: versionCode 7 (FCM support for this release candidate; increase again only when making the next bundle).

## Tests
* `npm run test:live` (server rules, auth, queue, ledger, dispatcher on an in-memory store with a fake APNs, contract file).
* `cd apple/NativeTests && swift test` (the state, words, dates and the server contract decoded by the app).
* `cd apple/LiveActivityKit && swift test && node verify.mjs`.
* `cd google/android && ./gradlew :app:testDebugUnitTest`.

## Limits that are real
* Android now has a data-only FCM start/update/end path alongside the page-driven fallback. The server flag
  `ACADEMIC_ANDROID_LIVE_FCM` is off by default and must remain off until a compatible Android build is distributed. Android
  delivery is best-effort under FCM priority, Doze, notification permission, and Google Play services; it is not an exact timer.
* The card cannot be tested end to end without a device and a real APNs key; the pushes were verified against a fake sender.
* Date-only deadlines fall at the end of the day in the zone the phone reports at registration.

## Phase 9: the calm charter on AcademicOS's cards (plan section 6.10)

Phase 1 was app-only. Phase 9 needs a server part, and that is a decision, not an accident: the card already had a server (push to
start, update tokens, a dispatcher, Cloud Tasks wakes), and three things the charter asks for can only be done there: the
instructor's counts must reach a phone with the app closed, the one alert must be told exactly once per device and moment, and the
person's choices (a kind off, alerts off, quiet hours) must be honoured when the app is closed. No new service, no always-on process,
no new spending. Old and new app and server interoperate (every new field is optional or defaulted on both sides).

### Two kinds, one card
| Kind | Whose | What it counts | Decisive moment |
|---|---|---|---|
| `deadline` | a student | the next deadline (system timer); «3 of 5 ready» when the project lists deliverables | one hour left, only for a deadline with a stated time |
| `teach` | an instructor | the next assignment deadline of the person's own courses; «12 of 40 in» for an individual assignment, «5 submitted» for a group or "either" assignment | none (an instructor's count is never an alert) |

Role and priority. `LivePriorityEngine` picks one card per person on a device: both kinds are `endsSoonest`; at the same second the
student's own deadline comes first. The other moment is the chip «و1 غيرها» / "+1 more" (`state.waiting`) and starts when the card
ends. A running card follows its own kind and never swaps to the other (server: `planLive` follows the key's kind; `pickStart`
chooses the soonest-ending among kinds not switched off). `LiveReconcile.plan(picking:)` ends every other card. The two kinds have
two card keys (`academic.next-deadline`, kept as it was, and `academic.teach`); the server names the kind in the start payload's
attributes (`{"kind":"teach"}`; a student's stays `{}`), and a card from an older build is the deadline card.

Not shown, on purpose. No professor or student cards for Jadwal (§8 answer 1). The instructor's card shows counts and a time, never
an assignment title, a course, a student name or a grade. Counts for the class total are only said for an individual assignment (a
group submits once per group) and never read smaller than what came in. A returned submission is not counted as «in».

Server alerts. Priority 10 is used exactly once, at the one-hour moment of a deadline with a stated time, and only when the person's
alerts are on (`alerts`); every other push is priority 5. A start payload keeps its `alert` object (silent, no sound). The alert is
told once per device and moment through a ledger (`academicLiveAlerts/<hash(device|moment|near)>`, a Firestore transaction), so a
re-register, a restart or a second instance cannot repeat it; a failed send frees the entry. Quiet hours (the person's own window, in
the person's own time zone) and the alert switch take the sound away, never the card. A card never shows 0:00: the hero is the
system timer, and at the moment the card says «انتهى الموعد» / "Deadline passed" in words; `stale-date` is the moment, so an old
card reads as old.

Wake chain (Cloud Tasks, free tier, no always-on service): the existing chain (a check when a project or submission is saved, the
moment a deadline enters the window, the deadline itself, a 15-minute heartbeat while a card is up) plus three new wakes: one
at `due − 1 h + 2 s` for the alert, one at `due − 7 h + 2 s` for a start token, and a check one minute after a count-only update that
was held. Instructor changes (a student submits, a grade is saved, an assignment is saved) wake the instructor through
`noteInstructorOf` (one task per ten-second slot); count-only updates are throttled to one per minute per card (`MIN_UPDATE_GAP_MS`).
Teaching reads happen in only two places: the server's own look at a person who has a registered card or start token, and the
dashboard when the native app asks with `GET /api/dashboard?live=1` (cached a minute per person). A plain web dashboard call does
zero teaching reads (tested). Counts are read for at most three assignments per look (`MAX_COUNTED_ASSIGNMENTS`), the nearest one
still ahead first, with equality filters and `count()` aggregates only (no new index).

Review round (what changed after the independent review).
* The alert says «one hour left», so it is only sent inside a five-minute band after the hour mark (`NEAR_ALERT_BAND_S`); a late or
  lost wake, an app opened in the last hour or alerts switched on late gets the card update but no alert, no sound, no priority 10.
* A card that ends hands over in the same pass: the dispatcher re-reads the registrations before starting the other kind, and books
  a look one minute later when a phone that can be started is left without a card.
* The chip (`waiting`) never counts a kind the person switched off, on the server and in the app alike; a kind off everywhere books
  no start or near wake.
* An older app build (its records carry no calm keys) never gets an instructor's card: its widget would draw a countless student-style
  one. It gets it once it updates and registers.
* A re-registration of the same push token keeps that phone's quiet hours and alert switch.

The person's choices. `POST /api/academic-live/settings` (the signed-in page's session) and `POST /api/academic-live/settings-device`
(the device key, for a phone with no page) take `quiet` («start-end» minutes since midnight, or `off`), `tz` (minutes), `alerts`
(`0`/`1`) and `off` (kinds, comma separated). Both are rate limited and validated; another person's device is `FORBIDDEN`. The same
keys also ride on the card and start-token registrations, and a registration with none keeps what the record already had.
Stored always with every key, so a choice taken back clears the stored copy.

Deploy order matters for the instructor card: deploy the server first. A new app with an OLD server cannot keep an instructor's card
(the old server accepts only a numeric moment key at registration and ends a card it does not recognise at its first 15-minute
look); the app therefore asks for a given instructor moment at most once per 20 minutes instead of in a loop. The student card is
unaffected.

The control screen. «شاشة القفل» / "Lock Screen" (`AcademicCardsScreen`, the shared `LiveScreenPage`): the card's preview, one main
switch, then the role's kinds, the alert switch and quiet hours. One row per screen opens it: «المزيد» on the phone, the sidebar on
iPad and iPhone Duo open (in the detail column). The main switch off ends every card, removes the start registration and tells the
server every kind is off; the per-kind choices come back when it is switched on. It adds no search, help or bell. It works offline: the choices are kept on the phone and posted when the server can be
reached (also at launch). A kind switched off or stopped ends its card at once and the server never starts it. The third hide of a
kind asks once («أوقفها» / «أبقِها»); stopping also turns the kind off on this page, and only that switch turns it back on. A hide
is remembered per moment (kind + moment key) in the kit's `LiveHideMemory`, with the legacy last-hidden key still sent to the server;
a swipe is a hide. Counters (shown / hidden / tapped) stay on the phone under the two static labels `deadline` and `teach`.

A reading never writes older counts over a card's own: a list read more than two minutes ago keeps the card's counts for the same
moment (`AcademicLiveCounts.merge`).

The ordinary notification. AcademicOS's ordinary APNs push (`native-push.ts`) always carried a sound. It now follows the same two
choices per phone: the settings call names the phone's APNs token (`apns`), the server keeps `calm` on that phone's push record
(only for the record's signed-in owner and tenant; an unknown token creates nothing), and `pushToUser` sends the banner with no
`sound` inside the person's quiet hours or with alerts off. Delivery is unchanged (the banner still arrives), a phone with no
choice rings as before, and the «التنبيهات» switch in Account stays the separate «do notifications arrive at all» switch.
The ordinary grade-release push is a separate path (`src/server/native-push.ts`): since 2026-12-19 it says the assignment and, unless the
tenant is a school / has a minor policy or the person turned it off, the score (see README «Notification text»). The new cards do not
duplicate it: neither card shows a title or a grade, and no «result» card was built.

### Every string on the Lock Screen (Arabic | English)
Card title (one of):
- «موعد تسليم» | "Deadline" (a deadline whose type the person did not choose)
- «واجب» / «مشروع» / «مناقشة» | "Assignment" / "Project" / "Defense" (the type the person chose)
- «موعد تسليم طلابك» | "Your students' deadline" (an instructor's)
- «تم الاستلام» | "Received" (the person handed in; stays 15 minutes)
Hero: the system's own countdown (Latin digits, never 0:00); when the moment has passed or the card is stale: «انتهى الموعد» | "Deadline passed".
Second line (joined with « · »): «الموعد HH:mm» | "Due at HH:mm" for a stated time, «نهاية اليوم» | "End of day" for a date only; then one of
«N من M جاهزة» | "N of M ready" (deliverables), «N من M سلّموا» | "N of M in" (an individual assignment), «لا تسليمات بعد» / «تسليم واحد» / «تسليمان» / «N تسليمات» (3-10) / «N تسليمًا» (11+) | "N submitted"
(a group assignment, or no class total), or, when there is no count, «وموعد آخر هذا الأسبوع» / «وموعدان آخران هذا الأسبوع» / «وN مواعيد أخرى هذا الأسبوع» /
«وN موعدًا آخر هذا الأسبوع» | "1 more this week" / "N more this week".
Chip: «وN غيرها» | "+N more" (another moment waits).
State word beside the amber hour: «قريب» | "Near". Button: «إخفاء» | "Hide" (changes nothing about a project, a submission or a grade).
Compact island: the timer (or the glyph for passed / received); minimal island: the glyph. Spoken sentence: title, time left as a duration, the count, the chip.
Banners (the only text that is not on the card itself): at the start of a student's card «موعد تسليم قريب» / «بدأ العدّ التنازلي» | "A deadline is coming" / "The countdown has started" (silent);
at the start of an instructor's card «موعد تسليم طلابك» / «تابع عدد التسليمات» | "Your students' deadline" / "Follow the submissions" (silent);
the one alert «موعد التسليم قريب» / «بقيت ساعة واحدة» | "Submission due soon" / "One hour left" (with sound only outside quiet hours and when alerts are on).
Stop question: «أخفيت بطاقة «موعد التسليم» أكثر من مرة. هل نوقفها؟» | "You have hidden the deadline card a few times. Turn it off?" (and the same for «موعد تسليم طلابك» | "the students' deadline card"), with «أوقفها» / «أبقِها» | "Turn off" / "Keep it".
Control screen: «بطاقات شاشة القفل» | "Lock Screen cards"; «موعد التسليم» | "Submission deadline" — «تظهر قبل موعد تسليمك بسبع ساعات وتنتهي عند التسليم.» | "Appears seven hours before your deadline and goes when you hand in."; «موعد تسليم طلابك» | "Your students' deadline" — «في ساعاتها الأخيرة: كم سلّم من طلابك. بلا أسماء ولا درجات.» | "In its last hours: how many of your students have submitted. No names, no grades."; «تنبيه قبل الموعد بساعة» | "Alert one hour before" with its footer; the kit's quiet-hours rows and strings.
Never on a Live Activity card: a project or assignment title, a course, a name, a grade, a score, a message, an amount. (The ordinary push is separate and does carry them, README «Notification text».)

### Not built, and why
- The student's «result released» card: the ordinary grade-release push says the assignment and the score (when allowed, see README «Notification text»); a card would only repeat it.
- Instructor «grading queue» and student «feedback arrived» cards: they would need names or grades, or a new read per instructor; deferred.
- Payment-adjacent cards: none. AcademicOS has no payment on a Lock Screen card, no money amount, no pricing (prices stay in dollars and off the card).
- Professor and student cards for Jadwal (§8 answer 1). Admin kitchen / accountant roles: skipped (§8 answer 5).
- Android: deferred until after Apple and Watch (§8 answer 6); its notifier text («إخفاء») is unchanged. No watch app for AcademicOS: the Smart Stack shows the small family of this card.

### Pictures
`LIVE_GALLERY_DIR=<scratch folder> swift test --filter AcademicLiveGalleryTests` inside `apple/NativeTests` (Arabic/English, light/dark, accessibility sizes ax1/ax3, Lock Screen / expanded / compact / minimal / small / stand / Always-On, 12 states: far, near, near with a waiting moment, date only, over, stale, received, and the instructor's individual, count-only, with a waiting moment, no count, stale). The pictures are not committed.

### Tests for the charter's section 10 scenarios
`tests/academic-live-calm.test.ts` (server) and `apple/NativeTests/Tests/NativeCoreTests/AcademicLiveCalmTests.swift` (phone): a card left static for two hours (the face holds no minutes: its hero is the system timer), offline and stale (a stale card has no timer and says «انتهى الموعد»), a relaunch from memory (a new book over the same defaults), two simultaneous moments (the sooner is the card, the other is the chip, then it starts), a hide followed by a new event, two devices (each keeps its own memory and tells the server its own choices; the alert is told once per device), and the app fully closed (the server starts the card and the phone reads and keys it).

### Deploy notes for this phase
1. The server first (`npm run test:live`, then the usual deploy). It accepts the new fields; an older app sends none and keeps the old behaviour. An older server ignores the new fields from a newer app. Either order is safe.
2. `scripts/setup-live-activity-events.sh` needs no change (same queue and service account).
3. The next Apple build number must exceed 2026121102 (the build now in review); release tooling overrides `CURRENT_PROJECT_VERSION`. The iOS target gains the kit files `LiveKitCalm`, `LiveKitCalmState`, `LiveKitControlCenter`, `LiveKitPatterns`, `LiveKitPatternViews` and the new `AcademicLiveCalm`, `AcademicLiveFaces`, `AcademicCardsScreen`.
4. Not verified without a device and a real APNs key: see below.

### Unverified
- On a real iPhone: the system timer inside the new faces, the amber hour, the chip, the control screen on iPhone Duo open, a push-to-start of the instructor's card with the app fully closed, the silent start banner, the one alert (sound and quiet hours), and a hide from the Lock Screen followed by the question.
- The server was verified against a fake APNs sender and an in-memory store; the real APNs behaviour of `alert` on a start, priority 5 vs 10 and `stale-date` is as documented by Apple, not observed here.
- The gallery pictures are drawn on the Mac with the timers frozen; Always-On dimming and the Smart Stack small family are drawn from the kit's own surfaces, not seen on a device.
- No Duo posture was exercised on a simulator (not used for Duo work); `sh apple/duo-check.sh` passes.

## Phase 10: beauty (charter 4.2, 4.4 to 4.6)
The kit's celebration, seasons and tinted/clear support are wired on the same faces (kit files unchanged; `apple/LiveActivityKit/BEAUTY.md`).

- **What celebrates:** only a student's own hand-in, «تم التسليم» (charter 4.4), once, on the Lock Screen card and once on the expanded island (separate slots). Never a passed deadline, an exam or a grade, never the instructor's card, the small family, the compact or the minimal island. The moment is one check bounce and a soft halo (1.2 s, then still), visual only, off under Reduce Motion and on the dimmed Always-On display. The card's words and layout do not change.
- **Real time only:** the card celebrates only when its state carries `receivedAt`, the hand-in time the server's store recorded (`submittedAtMs`). The key is OMITTED when the store has no real time (no «now» fallback). The phone's own reading of «received» has no time, so it never celebrates; a push delivered more than 90 seconds after the hand-in, a relaunch, or stale data does not celebrate either, and nothing is replayed.
- **Wire:** `AcademicLiveState.receivedAt` is optional. Server (`src/server/academic-live.ts`, `liveState`) adds it only on a received card; an older app ignores it (its decoder is tolerant), an older server omits it. `tests/academic-live.test.ts` pins it and the contract file has one new case, `received-with-real-time`.
- **Seasons:** Ramadan only, computed on the device by the kit (a small moon on the card and a gold tint on the leading disc; compact and minimal islands never carry it). AcademicOS holds no exam-period or competition dates in the live state (it carries a deadline, not an exam window), so none are injected and those two seasons never show.
- **Switches:** `AcademicLiveBeauty.celebrationEnabled` and `.seasonsEnabled` in `AcademicLiveFaces.swift`, both `true`. They are compile-time on purpose: the card is drawn by the widget extension, which shares no App Group with the app, so a per-person toggle could not reach it. Rollback is a one-line revert. No new screen and no new string.
- **Tinted and clear:** `LiveRenderStyleReader` wraps every widget region; the countdown face and the compact trailing value read the same style. Best effort and unverified (see below).
- **Gallery:** `deadline-handed-in`, `deadline-handed-in-peak` (the bounce's top frame), `season-ramadan-near`, `season-ramadan-handed-in`, on every surface, light and dark, Arabic and English.
- **Tests:** `AcademicLiveBeautyTests.swift` (request only for the student's real, fresh hand-in; once per key and slot; refused on old, stale or future times without spending the key; wire decoding; Ramadan only; scans of the whole widget, Shared, Screens and kit directories for audio/speech APIs, price/currency/grade words and named images; every target that compiles the pattern views also compiles the new kit files).
- **Deploy order:** server first (it only adds an optional key), then the next Apple build. Until the server is deployed the app simply never celebrates.
- **Unverified (no device):** the animation inside a real Live Activity (`onAppear`/`onChange` in the extension), Reduce Motion in the extension, whether a Live Activity ever receives the tinted/clear mode, StandBy, Always-On, and how quickly the server's wake after a submission reaches the phone (a late push is correctly refused, so the moment may often be skipped).
