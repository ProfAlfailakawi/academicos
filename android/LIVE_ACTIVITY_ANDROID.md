# Android live deadline notice

The current native notification shows the nearest academic deadline after the web dashboard loads. It does not start from FCM while the app is closed. It uses one notification ID and a countdown; Doze, offline operation and lock-screen rendering need device validation.

The public lock-screen version contains only “AcademicOS · You have an update” or “AcademicOS · لديك تحديث”. The detailed deadline state remains private. Titles, names, grades, questions and assignment text must not appear on the lock screen.

Rollback requires a reviewed replacement Android build that keeps generic public lock-screen wording.
