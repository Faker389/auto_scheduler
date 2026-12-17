# Auto Scheduler

Speak it. Schedule it. Share it.

A Flutter calendar workspace backed by Firebase Auth and Firestore, with shared
calendars, live event views, text/voice event proposals and Android widgets.

```text
flutter pub get
flutter run -d chrome
```

The existing Firebase configuration is retained. Use a staging account for
development and authenticated end-to-end tests.

Read [PRODUCT_AUDIT.md](PRODUCT_AUDIT.md) for the original architecture and
[DELIVERY.md](DELIVERY.md) for implemented capabilities, verification commands,
the optional AI service contract and remaining production release gates.

The calendar security policy in `firestore.rules` is a **review candidate**.
It is isolated from production configuration and must be combined with a
complete private-profile and invitation backend before deployment.
