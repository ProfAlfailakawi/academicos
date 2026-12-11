# «حسابٌ واحد» — Linked Apple / Google sign-in

An existing AcademicOS account (created exactly as today: email + password in Firebase
Authentication) can link an Apple and/or a Google identity, then sign in with one tap.
The identity is only another door into the same Firebase user.

## Rules

| Rule | How it holds |
|---|---|
| Accounts are created only as today | No route creates a Firebase user. An identity that is not linked gets «غير مربوط» (`not-linked`). |
| Only a signed-in user links | `POST /api/auth/identity/link/start` and `/link/confirm` require the normal Firebase session. Linking also needs a **password** sign-in less than 10 minutes old (`firebase.sign_in_provider == "password"` and `auth_time`); otherwise the page asks for the password and calls `reauthenticateWithCredential`. |
| Matching | `sha256(provider + "|" + sub)` only. Email is never compared. Firebase provider linking (`linkWithPopup`) is **not** used, because it matches by email and creates users. |
| No admin from email | Sign-in mints `createCustomToken(uid)` with **no developer claims**. The session's `email`, `email_verified` and `role` therefore come from the Firebase user record, never from Apple/Google. `isPlatformOwnerEmail` (server.ts) only ever sees the account's own verified email. **Default deny:** only accounts whose every role is in `LINKABLE_ROLES` (`student`, `student_group_leader`, `teaching_assistant`, `professor`, `employer`) can link or be reached through a link. Every other role (department/college admin, course coordinator, platform and tenant admins, owner, unknown claims, the owner-email fallback) gets `admin-excluded`; so do accounts with two-step verification (a custom token carries no second factor). |
| Revocation | Each link stores the account's `tokensValidAfterTime`. Firebase moves it on password change, password reset, email change, "sign out of all sessions", disable and role change (`revokeRefreshTokens`), so any of these drops every link. A deletion request (`/api/lifecycle/deletion-request`) calls `revoke()` explicitly; a deleted user can't be reached. |
| One-to-one | One identity → one account; one identity per provider per account (Firestore transaction). |
| No leaks | No ID token, `sub`, ticket, custom token or email in logs or audit entries (test `no token, subject, ticket or email…`). |
| Off by default | No button and no working route until `IDENTITY_GOOGLE_CLIENT_ID` / `IDENTITY_APPLE_SERVICES_ID` are set. |

## Flow (web)

1. `POST /api/auth/identity/{signin|link}/start {provider}` → provider URL + `bind`. `state`, `nonce`, `bind`
   are random 256-bit, single-use, 10 minutes (`identityOnce` in Firestore; Cloud Run has several instances).
   `bind` is kept in `sessionStorage` of the starting tab (Firebase Hosting strips cookies other than `__session`).
2. Google: `response_type=id_token`, `response_mode=fragment`, `scope=openid email`.
   Apple: `response_type=code id_token`, `response_mode=fragment`, **no scope** (no name/email). The `code` is never redeemed.
3. The provider returns to `/auth/identity/<provider>/return#id_token=…&state=…` — a page of the app itself.
   `main.tsx` reads and wipes the fragment before anything renders; the page posts it to
   `POST /api/auth/identity/<provider>/complete` with App Check like every other call.
4. The server verifies the ID token with `jose` against the provider JWKS: RS256 only, exact issuer,
   `aud` = our client ID, `azp`, `maxTokenAge` 15 min, required `sub/iat/exp/nonce`, constant-time nonce.
5. The result is a single-use 2-minute ticket. Sign-in: `POST /redeem` → custom token → `signInWithCustomToken`.
   Link: `POST /link/confirm` with the same account's session.

## iPhone app (iOS 17.4+)

`IdentitySheet.swift` registers the `academicosIdentity` handler only on iOS 17.4+. The page makes a PKCE pair,
registers the challenge (`{native:{challenge}}`), and asks the app to open `ASWebAuthenticationSession` on
`/api/auth/identity/app/start?challenge=…`. The sheet ends on
`https://academicos-edu.web.app/app-handoff/done#code=…` (fragment, never query), captured with
`.https(host:path:)` — only an app with `webcredentials:academicos-edu.web.app` can receive it. The code is
redeemed only with the verifier the page kept. Older iOS, the Mac app (`AcademicOSMac` UA) and Android hide the buttons.

## Owner setup (not done in code)

1. **Google Cloud console** (project of the Firebase app): create an OAuth 2.0 **Web application** client.
   - Authorized JavaScript origin: `https://academicos-edu.web.app`
   - Authorized redirect URI: `https://academicos-edu.web.app/auth/identity/google/return`
2. **Apple Developer**: create a **Services ID** with Sign in with Apple, primary App ID `com.dralfailakawi.academicos`
   (team `55V8UB9X3H`). Domain `academicos-edu.web.app`; return URL
   `https://academicos-edu.web.app/auth/identity/apple/return`.
3. **Cloud Run** `academicos-app` (europe-west2): set `IDENTITY_GOOGLE_CLIENT_ID` and/or `IDENTITY_APPLE_SERVICES_ID`
   (not secrets). Optional `IDENTITY_EXTRA_ORIGINS` for a staging host (register its return URLs too).
4. **IAM**: `createCustomToken` signs with the runtime service account. If no service-account key is configured,
   the runtime service account needs `iam.serviceAccounts.signBlob` on itself
   (role *Service Account Token Creator*). The existing impersonation feature already depends on this.
5. **Hosting deploy** for the AASA `webcredentials` entry (`hosting/.well-known/apple-app-site-association`).
6. **iOS**: the next App Store build (build 10) carries the sheet and the `webcredentials` entitlement.
7. Optional: a Firestore TTL policy on `identityOnce.expiresAtTtl` to delete abandoned flows.

No Firebase Authentication provider needs to be enabled: Apple/Google are verified by our server, and the
session is a Firebase custom-token sign-in.
