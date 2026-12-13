# أكاديمك on Apple Watch (AcademicOS)

A companion of the iPhone app, read-only. The watch has no sign-in, no network and no `URLSession`: the iPhone hands over one
ready reading (the shared kit in `apple/WatchKit`, see its `WRIST.md`). Level ب: watch faces, a Smart Stack card and one screen.

## What the wrist shows

| Who | The screen | Face / complication | Smart Stack «مواعيدي» |
|---|---|---|---|
| Student, group leader | the next deadline (kind word, live count in its last day, «3 أيام» before), «الجاهز 3 من 5», the next three, «مناقشتك اليوم» on a defense day | «واجب · 5 ساعات», the count in the circle | rises in the last day, high in the last hour, all day on a defense day |
| Professor, course coordinator, teaching assistant | their students' next deadline, «سلّم 12 من 40» (individual) or «5 تسليمات» (group) | «12/40» | rises in the students' last seven hours |
| Anyone else | an administrator with instructor rows gets the instructor's wrist, otherwise the student's | | |

States (the kit's): waiting for the iPhone, signed out, an old reading (more than 12 hours, never counted from), no deadlines,
all known deadlines passed. Each says «افتح أكاديمك على الآيفون» where the iPhone is the answer.

Never on the wrist: a title (project, assignment, course), a person's name, a grade, a rank, a question, a message, an amount,
an address, a phone number. Each moment crosses as a time, a kind key (`assignment`, `project`, `defense`, `deadline`) and two
counts; the title field is always empty.

## Where the data comes from (no server change)

The dashboard reading the app already makes for its Lock Screen card (`NoticesData.load`: `/api/dashboard?live=1`, its
`upcoming` and `liveTeaching` lists). Only a live reading updates the watch; the stored copy and a reading whose dashboard
failed never do. `AcademicWatchLink` keeps the last live reading per account, reduced to dates, kinds and counts; signing out
removes it and tells the watch.

## Haptics (all through the kit's single `WatchKitHaptic.fire`)

- A student's deadline: `reminder` a day before (24 hours before a stated time; 10:00 the day before for a date-only deadline),
  and `reminder` an hour before a stated time only when the iPhone's Lock Screen card will not sound its own one-hour alert
  (the deadline card or its alert switched off). Otherwise that alert reaches the watch by itself and the wrist stays quiet.
- An instructor's moments never tap.
- One event id each; a cue found late is consumed, never played late (30 minutes' grace a day before, 5 minutes at the hour).
- Quiet hours: the kit's standard 22:00-07:00 (`AcademicWristFlags.quietHours`), waiting on the owner's decision.

## «افتح على الآيفون»

Handoff `com.dralfailakawi.academicos.watch.open` with a screen name only: `calendar` opens the calendar, `courses` the
instructor's courses (`/app/professor`). Anything else is ignored.

## Gaps (kept honest)

1. «بلا تصحيح: 8» (ungraded) and open clarification questions are not on the wrist: the phone holds no such counts. Both need a
   lightweight server count endpoint (a server request, not done).
2. A student's «3 من 5» is the project's deliverables ready, not how many group members are done.
3. A teaching assistant sees instructor rows only for courses the server lists as theirs (the dashboard lists the courses a
   person owns), so a TA may see the empty state.
4. No silent push wakes the iPhone to refresh the watch; the reading is as fresh as the last time the app read the dashboard.
5. Not built here: no Xcode or Swift in this environment. Needs a build in Xcode and a run on a real Apple Watch.
