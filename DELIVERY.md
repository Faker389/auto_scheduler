# Redesign delivery and release gates

## Android home-screen widgets

- **Calendar** replaces the original agenda widget. It defaults to 4 × 4 cells,
  resizes horizontally and vertically, shows a Monday-first month grid with
  event indicators, and adds an agenda when tall enough. Tap the calendar name
  to cycle through All calendars and individual calendars. Each widget keeps
  its own selection and month. Arrows browse months; the month heading returns
  to today. Tapping a day opens that date and calendar in the workspace.
- **Quick schedule** defaults to 3 × 1 cells and can shrink to 2 × 1 where the
  launcher permits. Android RemoteViews do not support editable text inputs:
  the prompt/send control opens the app with the input focused; the microphone
  opens speech capture. The transcript is editable before previewing events.
- Profile offers **Add calendar widget** and **Add quick schedule widget**
  using the launcher's pin request, with manual widget-picker instructions on
  unsupported launchers.
- Enable **Show calendar details in Android widgets** in Profile to display
  calendar names and event titles. Hidden, archived and inaccessible calendars
  are excluded. Sign-out clears the native snapshot and per-widget selections.
  This is a local preview updated while the app syncs, not a background Firebase
  worker. The footer shows the last update and opens the app to refresh. Large
  workspaces keep the 500 events nearest today and label the preview partial.
- Local English scheduling accepts a calendar suffix, for example
  `Team meeting tomorrow at 10am for 30 minutes in Work calendar`.
  Requests without a name use the selected calendar. Unknown or ambiguous
  names require clarification. Review & save uses the existing event editor
  and transactional permission checks. Nothing is written just by interpreting
  a request. Broader natural-language requests require the configured AI service.
- Widget installation requires a rebuilt Android binary; Flutter hot reload
  and web builds cannot register native widget providers. Launcher cell sizes
  vary. iOS WidgetKit remains unimplemented.

Widget validation: 21 Flutter tests pass, including named-calendar resolution,
unknown/duplicate-name rejection, native handoff, sign-out snapshot clearing,
selected-day navigation, and request-to-event-editor review. Static analysis
has no errors or warnings (info lints remain). Android debug and release APK
builds succeed. Both widgets were placed and rendered on a Pixel emulator;
month navigation and return-to-today were exercised. Authenticated Firestore
saves and microphone recognition on a physical phone still need device QA.

This is a working redesign of the Flutter workspace, **not completion of the
entire production specification**. No production rules, data migrations or
external services were deployed. Existing Firebase project configuration and
authentication integrations remain in place.

## Implemented

- Shared light/dark/system themes, responsive mobile navigation and desktop
  sidebar, global scheduling action, invitation badges, reusable loading,
  empty and error states.
- Live combined calendar filtering, search, day/week/month/year/agenda views,
  today navigation, date swipes, month long-press creation, time-slot creation,
  overlap lanes, current-time line and selected-day agenda.
- Progressive event editor with title, calendar, start/end, all-day, device
  timezone, location, notes, priority and stored reminder preference.
  Conflict warnings, confirmed deletion and creation Undo. New writes carry
  UTC instants, creator, updater and revision. Transactions recheck permissions
  and reject stale revisions. Stable creation IDs prevent duplicate retries
  while the editor remains open. No success message precedes a committed write.
- Personal/family/team calendar creation, customization, duplication, archive
  and restore, favorite, move-to-top, hide, default selection and confirmed
  deletion. Duplication is atomic and limited to 400 events. Deletion refuses
  oversized operations rather than partially deleting them.
- Member roles and overrides, ownership transfer, member removal and leaving.
  Live access loss removes event subscriptions and cached visible events.
  Invitation creation, acceptance and removal use transactions. Contact and
  invitation screens use real Firestore data. Exact-email lookup replaces
  downloading the user directory in the new People flow.
- Local English quick-scheduling grammar produces multiple editable one-time
  proposals; unsupported instructions and ambiguous times require clarification.
  Optional authenticated HTTPS AI interpretation adapter. No simulated chatbot.
- Explicitly activated speech recognition, live transcript, audio-level display,
  stop/error states and platform fallback to typing. The app does not persist
  audio; platform speech services can process audio under their own policies.
- Android resizable month-calendar and compact quick-schedule home-screen widgets,
  calendar switching, agenda preview and foreground text/voice handoffs. Event details require an
  explicit profile opt-in; sign-out clears the snapshot.
- Display-name editing, appearance preference, private account section, honest
  subscription availability, standards-based ICS clipboard export.
- Skippable first-calendar onboarding with display name, usage category,
  create/join actions, editable sample command and Android widget guidance.
- Review-only Firestore calendar policy with emulator tests. No paid checkout,
  fake prices, fake member identities or mock schedules in the application.

## Backend release blocker

`firestore.rules` is an independently tested **calendar-domain policy**, not a
drop-in replacement for the unknown production policy. `firebase.json` does
not reference it. `firebase.emulators.json` is exclusively for local testing.

The existing `users/{uid}` document combines email/phone, relationship arrays,
calendar invitations and plan entitlements. The candidate intentionally denies
the users domain; deploying it as-is would break sign-in profile loading,
contact lookup and sharing. Before production:

1. Export and review the currently deployed rules and representative legacy
   documents in a staging project.
2. Split opt-in public profiles from private account data. Move exact-email
   discovery and invitation creation to authenticated, rate-limited server
   endpoints that do not reveal private profile fields. Add expiring invitation
   documents/tokens, block/report controls, and server-side accept/decline.
3. Make entitlements server-owned. Add trusted audit triggers, redacted
   availability documents, and recursive deletion jobs. A calendar deletion
   racing with an event creation may otherwise leave an inaccessible orphan
   subcollection. The client batch fixes partial deletion of the records it
   read, but cannot replace a recursive server deletion job.
4. Merge the calendar policy into the complete staging policy, test every
   invitation/profile/account operation, then deploy with a backup/rollback
   plan. Client role checks are usability checks and cannot secure production.
5. Roll out schema-aware clients before relying on `roles`, overrides or event
   UTC/revision fields. Older clients do not understand these optional fields.

The emulator suite verifies calendar isolation, viewer and free/busy read
restrictions, contributor ownership, creator spoofing, escalation denial,
revocation, legacy ownership, invitation acceptance and ownership transfer.
It does **not** certify the production backend or the unfinished users policy.

## AI service contract

Supply `--dart-define=SCHEDULING_API_URL=https://your-service/interpret` to enable
the remote adapter. Without it, the assistant clearly identifies its local
English quick-scheduling capability.

The client POSTs Firebase ID-token bearer authentication, `input`, local `now`,
`utcOffsetMinutes`, and candidate calendar IDs/names. The server must verify the
token and fetch authoritative calendar permissions; client-supplied calendars
are context, not authorization. Never embed provider secrets in Flutter.

Response: either `{"clarification":"a question"}` or:

```json
{
  "proposals": [
    {
      "action": "create",
      "title": "Gym",
      "calendarId": "an-authorized-id",
      "startUtc": "2026-12-18T06:00:00Z",
      "endUtc": "2026-12-18T07:00:00Z"
    }
  ]
}
```

Only these proposal fields are accepted. Unsupported actions/fields, malformed
timestamps, more than ten proposals and inaccessible calendars are rejected.
Interpretation does not execute writes. Each proposal opens the editor for
calendar/time review and explicit confirmation; event writes use the same
transaction path as manual creation.

## Platform and reliability limitations

- Android widget snapshots update while the authenticated app synchronizes.
  The widget explicitly says to open the app to refresh. It is not a background
  calendar-sync worker. Resizing taller reveals the agenda. Launcher, microphone,
  offline launch and sign-out behavior still require physical-device QA.
- iOS microphone usage descriptions are configured. An iOS WidgetKit target,
  App Group, App Intents/Siri Shortcuts, signing and Xcode/device validation are
  not implemented. Windows cannot build or validate these.
- Current events use the device timezone. Legacy local date/hour values are
  preserved; their historical timezone cannot be inferred. IANA timezone
  selection, recurrence expansion/exceptions, DST ambiguity handling for remote
  timezones, and cross-device all-day semantics remain work.
- Transactions require connectivity. Cached read state is labeled; there is no
  durable offline creation queue or general simultaneous-edit merge engine.
  Existing clients can bypass revision conventions until the backend and
  client rollout enforce them.
- Reminder values are stored, but no background reminder delivery worker is
  configured. The editor says so. Inbox currently contains invitations and
  contact requests, not invented reminders/activity.

## Specification still to implement

- Full localization, selectable timezone preferences, account deletion/export/session
  management, accessibility preferences and profile photo upload.
- Public/private profile migration, secure links/QR invitations, notification
  workers, activity history, free/busy feed and granular event privacy.
- Recurrence and exceptions, participants/RSVP, attachments, event move/share,
  richer reminder rules and per-calendar timezone configuration.
- AI editing/moving/deleting/search/summaries, mutual availability, alternative
  suggestions, user-approved memory, multilingual interpretation, bulk atomic
  execution and opt-in low-risk automation.
- iOS and large native widgets, Siri/Android assistant integrations.
- Google/Outlook/Apple calendar sync, ICS import, offline queue and conflict
  merging, billing products/entitlements/purchase restoration and usage limits.
- General drag reordering (move-to-top is implemented), native file export and
  large-calendar pagination/server-side deletion.

## Verification

Run:

```text
flutter analyze
flutter test
firebase emulators:exec --only firestore --project demo-auto-scheduler --config firebase.emulators.json "node --test test/security_test.mjs"
flutter build apk --debug
flutter build web
flutter build windows
```

Use a staging Firebase account for authenticated end-to-end QA; unit/widget and
emulator tests do not exercise production Google/Facebook configuration,
production rules or billing. The APK uses the existing debug signing config.

Validation on Windows with Flutter 3.29:

- Static analysis: no error or warning diagnostics; info/lint diagnostics remain.
- Flutter tests: 15 passed, including enlarged-text responsive layouts, midnight
  proposals, malformed dates, role policy, multi-event interpretation and ICS.
- Local Firestore emulator: 10 authorization tests passed.
- Web, Windows release and Android debug builds succeeded. Android minimum SDK
  was corrected to 23 to satisfy the existing Firebase Auth dependency.
- Android compilation reported third-party Kotlin incremental-cache/deprecation
  messages and successfully produced the APK using the compiler fallback.
- iOS, physical-widget interaction and authenticated production flows were not
  validated.
