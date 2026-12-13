# Android live deadline notice

The app keeps one low-importance, silent notification. The page can render it from the dashboard; the existing Cloud Tasks wake path can also start, update, or end the same notification while the WebView is closed. The Android sender is fail-closed and stays disabled unless the server is explicitly configured with `ACADEMIC_ANDROID_LIVE_FCM=1`. FCM registration uses the authenticated `/api/academic-live/start-token` session route. It reuses the existing dispatcher and Cloud Tasks queue; it adds no always-on process or paid service.

FCM is data-only. The allowlist contains a fixed action and moment kind, a due-time key, due/expiry timestamps, enum submission kind, bounded counts, locale, and a SHA-256 device-key binding. It does not contain project/course ids, titles, names, grades, free text, or notification text. A device rejects unknown, expired, malformed, or mismatched-session events without opening the WebView or making a network request. The client shows one card and accepts `update` only for its current moment. Ended and received notices time out; hide remains local to the same event key.

## Lock-screen text

The public version says only “AcademicOS · You have an update” or “AcademicOS · لديك تحديث”. On an unlocked device, the fixed title can be “Deadline”, “Assignment”, “Project”, “Defense”, “Received”, or “Your students' deadline” (Arabic equivalents); the secondary line may show only bounded counts such as “12 of 40 submitted” or “2 more this week”. Names, grades, questions, project/course titles, and assignment text never appear in either FCM data or lock-screen text.

## Release order and rollback

Deploy the backward-compatible server first. Its flag remains off until an Android build with the FCM registration and receiver is distributed. Rollback is to turn off `ACADEMIC_ANDROID_LIVE_FCM`; the older page-driven notification and APNs path remain available. A replacement Android build may then remove FCM support while retaining the generic public wording. Never use real FCM sends in tests.

The CI runner compiles and tests the Java code with no production `google-services.json`; the real local Firebase configuration stays outside Git. This Mac has no Android SDK, so no device build, Android 16 promoted surface, lock-screen/AOD, Doze, offline-two-hour, two-device, or closed-app FCM end-to-end run was performed here. No Android notification screenshots have been generated. CI must be treated as source/build verification only, not device proof. FCM delivery still depends on Google Play services, notification permission, network, and Android background policy.
