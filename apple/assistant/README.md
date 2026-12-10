# Assistant kit (text-only assistant, morning brief)

A small, copyable kit for the Apple apps: a typed assistant that turns Arabic or English text into one action from an
allow-list, plus a daily local "morning brief" notification. It never speaks, never calls a server model, and never sends
user data anywhere new. First used in أكاديمك (`apple/ios/App`, `apple/macos`).

## What is shared (copy `apple/assistant/Kit/` as is)

| File | What it does |
| --- | --- |
| `AssistantText.swift` | Arabic/English normalization (diacritics, alef/hamza/taa marbuta/ya, tatweel, Arabic-Indic digits), language by script, light stemming, typo-tolerant word match, times as people write them ("٧ ونص", "8 الا ربع", "6:30pm", "half past six"), clock text with Latin digits. |
| `AssistantCore.swift` | Types: `AssistantAction` (id, kind answer/open/change, words, phrases, required params), `AssistantPlan`, `AssistantCard`, `AssistantTarget`. `AssistantMatcher`: the deterministic matcher (scores words and phrases, picks a screen, reads a time) and `validate(_:)`, which every plan passes before anything runs. `AssistantBriefSettings`. |
| `AssistantEngine.swift` | Chooses the engine at run time: Apple's on-device Foundation Models with one tool whose argument schema is the allow-list (anyOf ids/screens), only when the model is available **and** supports the text's language; otherwise the matcher. Model output is validated by the same `validate`. 6 s timeout, then rules. |
| `AssistantView.swift` | `AssistantHost` protocol, `AssistantSession`, `AssistantSheet` (text field, chips, cards, «تأكيد» / «إلغاء» for changes). Uses the family Kit tokens (`KitTheme`, `KitMotion`, `KitPress`). |
| `AssistantBrief.swift` | `AssistantBriefCenter`: permission, user time (default 7:00), the next seven mornings as local notifications (one request id per day, `assistant.brief.yyyy-MM-dd`; reschedules are serialized, the newest wins), background refresh (BGAppRefreshTask) at least 90 min before the next brief, `forget()` on sign-out (cancels any reschedule in flight first). `AssistantBriefControls`: toggle + time picker for a settings screen. |

The kit depends only on SwiftUI, UserNotifications, BackgroundTasks (iOS) and the app's existing Kit design tokens.

## What each app supplies

1. **The allow-list** (pure, testable): a function returning `[AssistantAction]` for the current context (role,
   screens, state). Example: `apple/ios/App/App/Screens/Logic/AcademicAssistantLogic.swift` (`AcademicAssistantCatalog`).
   Mark every action that changes something as `.change`: it only runs after «تأكيد».
2. **The brief's words** (pure): facts kept without titles or personal text, and a composer for no data / one / many.
   Numbers older than 36 h at the brief's time are not stated; a hedged line sends the person to the app instead.
   Example: `AcademicBrief` in the same file.
3. **A host** conforming to `AssistantHost` and `AssistantBriefSource`: builds cards from the app's own data (never from
   model text), performs confirmed changes, and opens places only through the shell's validated paths. Example:
   `apple/ios/App/App/Assistant/AcademicAssistant.swift`.
4. **Entry points**: a row in «المزيد» and the iPad sidebar, an item in the Mac Go menu, ⌘K, an App Shortcut (`OpenAcademicAssistantIntent`), optionally
   a Control. Present the sheet with `AssistantSheet(host:briefFooter:)`.
5. **Wiring**: in `didFinishLaunching` set `AssistantBriefCenter.shared.source` and call
   `registerBackgroundRefresh(id:)`; add the id to `BGTaskSchedulerPermittedIdentifiers` and `fetch` to
   `UIBackgroundModes`; call the host's `record(...)` whenever fresh data loads; call `forget()` on sign-out.
6. **Project files**: add the Kit folder as a group and the files to the app target (iOS and Mac).

## Rules to keep when copying

- No spoken output (no speech synthesis, no Siri dialog that speaks). Notifications use the default sound only.
- No server LLM and no new running cost. If an app needs one, stop and ask the owner.
- Model output is untrusted: only ids from the allow-list, screens the page published, times in range. Never turn model
  text into JavaScript, a URL or a card's text.
- Nothing destructive runs automatically; every change shows a confirmation card first.
- Keep the Duo rail and the existing navigation; the assistant is one row and one shortcut, not a new tab.

## Tests

`apple/NativeTests` links the pure files (`AssistantText`, `AssistantCore`, `AssistantEngine`, the app's catalogue) and
tests normalization, times, matching in Arabic, Gulf Arabic and English, validation, the brief composer and Spotlight
mapping: `cd apple/NativeTests && swift test`.

## Screenshots without an account (debug builds only)

`AcademicAssistantDemo` (in `AcademicAssistant.swift`, `#if DEBUG`) opens the sheet with fixed data at launch:
`xcrun simctl launch <device> com.dralfailakawi.academicos -assistantDemo ""` (brief card), `-assistantDemo confirm`
(a change waiting for «تأكيد»), `-assistantDemo answer` (a read-only answer). Add `-assistant.brief.enabled YES` to show
the time row. Its «تأكيد» changes nothing. None of it is compiled into release builds.
