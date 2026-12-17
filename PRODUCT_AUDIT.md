# Auto Scheduler implementation audit

Flutter 3.29 / Dart 3.7. Firebase Auth supports email, Google and Facebook;
Firestore stores users, schedulers and nested events. Hive stores the signed-in
profile. Named routes previously opened independent, heavily styled screens.
Calendar views each fetched their own data. Sharing uses members, taskPermission,
peoplePermission and pendingRequest arrays. Legacy documents use both ownerId
and ownerID. Events use local date/hour strings without a timezone or end.

Existing integrations must retain these collection paths and legacy fields.
Generated plugin files and pubspec.lock were already modified before this work.

## Gaps found

- AIChatScreen simulated responses; there is no AI server endpoint in this repo.
- PaymentPage rendered a fake card payment form; no billing provider exists.
- No Firestore rules, server functions, invitation token service, notification
  delivery service or emulator configuration was present.
- Contacts were discovered by downloading the users collection.
- There is no OAuth calendar sync, recurrence engine, native widget target,
  StoreKit/Play billing integration, or server-side audit history.
- Existing client permission checks cannot establish backend authorization.
- Existing local date strings cannot reliably identify historical instants
  across timezones. Do not silently migrate them using the current device zone.

## Delivery approach

Build a single responsive workspace and shared theme, live calendar data,
combined views, progressive event editing, compact management, real invitation
actions and profile preferences. Keep legacy fields readable and add optional
fields without rewriting existing records. Show actual loading and failures.
Replace simulated AI/payment success with honest capability states.

Security rules and any server contract must be reviewed and tested before
production deployment. Do not deploy a replacement ruleset over unknown
production rules. Platform/provider-dependent work is tracked in the delivery
notes rather than represented by fake working controls.
