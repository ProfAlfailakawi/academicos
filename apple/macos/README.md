# أكاديمك / AcademicOS for macOS

A native SwiftUI window (target `AcademicOSMac`, same bundle ID and marketing version as the iOS app), Arabic or
English exactly as the page is (the page's language switch drives the whole window, RTL or LTR):

- **Sidebar** (NavigationSplitView): the signed-in account's real destinations as the page publishes them
  (`window.__nativeNav`, src/native/nativeNav.ts), grouped as the page groups them. A student or a visitor gets the
  page alone, full width (no chrome around an exam), as on iPhone.
- **Menus**: ⌘1…⌘9 destinations, ⌘R reload, ⌘F quick search, ⌥⌘F find in page (⌘G / ⇧⌘G), ⌘[ / ⌘] back/forward,
  ⌘O upload files to the page, ⌘P print, zoom, ⇧⌘A account. Settings (⌘,): theme auto/light/dark (the same
  choice as the site's account menu).
- **Native screens**, compiled from `apple/ios/App/App` (NativeKit, Screens, Screens/Logic, Shared, ShellCore):
  Projects, Calendar, Notifications, Courses — real data through the page's own session (AcademicWebTransport).
- **Web container** (`Sources/MacWebHost.swift`): JS panels, `<input type=file>` open panel, files dropped on the
  page go to its own drop zones, files dropped elsewhere (or ⌘O) go to the page's file field, child windows in a
  sheet, downloads with a save panel + Quick Look + Show in Finder, `window.print()` → print panel.
- **Navigation** (`Sources/MacPolicy.swift`, unit-tested in `apple/NativeTests`): only the site's exact host stays
  in the window (main frame only); everything else opens in the default browser.
- **Sign-in** is the site's own e-mail/password form (Firebase Auth over fetch), inside the window.
- App Sandbox: network client, user-selected files (open/save panels), print. No ATS exceptions.

Build without signing:

```sh
xcodebuild -project apple/macos/AcademicOSMac.xcodeproj -scheme AcademicOSMac -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```
