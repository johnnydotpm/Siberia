# mobiDziennik 0.1.0

This experimental adapter verifies an account and its school sync. It supports
student and parent logins and exposes the primary school context. The school
login is the profile label. A parent account does not discover linked pupils
because their selector is part of the server-provided interface.

Enter the provider-supplied HTTPS school server address and the mobiDziennik
email and password. The provider's central login must return a sync URL on
the configured origin. If device approval is required, the adapter reports
`account_action_required`. Complete enrollment or approval with the official
client. Acceptance of Siberia's requests still requires an authorized test
account.

The version declares `authenticate` and `accounts`. It submits empty lesson and
form maps during initial sync. It leaves grades, timetable, attendance, tasks,
messages and justification submission unavailable. Release 12.13 of the inspected
Android client downloads the controller code and response schemas for those
screens. School templates are discarded.

The [implementation handoff](https://github.com/johnnydotpm/Siberia/tree/docs/music-diary-reverse-engineering-2026-10-25/docs/integrations/music-diaries/plugin-kit/providers/mobidziennik)
contains the request ledger and APK evidence. To extend this adapter, capture the
specific grade and attendance controllers and anonymized responses from an
authorized account. Add a parser and a synthetic test for each response shape
before declaring the corresponding operation.
