# Prymus 0.1.0

| Siberia feature | Source and behavior |
| --- | --- |
| Account | Student enrollment via a 10-character token, a device ID and signing prefix issued for an authorized integration. |
| Grades | Current grades, weights and average inclusion. The cache also retains school-calculated averages, final/proposed grade records and class aggregate counts keyed by assessment. The Grades screen displays school-calculated pupil averages for the selected semester. |
| Attendance | Absences, excused absences, late arrivals and unknown statuses. The screen displays the school's current-month, current-term and school-year percentages. |
| Timetable | Scheduled lessons within the requested date range, with times, teacher and room. |
| Homework | Assignments with a deadline. Assignments without one are retained in module metadata. |
| Announcements | Student-facing announcements from the snapshot. |

This first release reads the snapshot API used by Prymus 1.2.68 over verified
HTTPS. Enter the authorized configuration in Siberia's sign-in form. The token
and signing prefix belong in the app's secure account store. No credential is
embedded in the release. The compiled adapter is tested against synthetic
responses, including an independently calculated hourly signature. Backend
acceptance and device registration require a live test with an authorized account.

Each requested module receives a fresh snapshot through the current plugin ABI.
The SDK caps each response at 1 MiB. A missing primary array raises
`module_unavailable` so old data can be retained. The statistics cache holds the
school's original percentages, and the app rounds valid values to one decimal
when displaying them. Counts taken from absence and late records alone cannot
produce school attendance percentages.

Parent mode, electronic justification submission, messaging and attachments
require separate host support. Standard attendance marks can show which absences
the school has already excused. This release offers no action that submits an
excuse. The existing Siberia absence flow sends a message and is separate from
Prymus's justification workflow.

The [implementation handoff](https://github.com/johnnydotpm/Siberia/tree/docs/music-diary-reverse-engineering-2026-10-25/docs/integrations/music-diaries/plugin-kit/providers/prymus)
contains the operation ledger, statistical formulas, wire models and further
verification gates. Before enabling submission, verify the school's parent grant
and the server response for one deliberate, confirmed submission. Use the
attendance record IDs from that student's latest snapshot.

REA inspected the snapshot DTO `pl.bialystok.zeto.prymus.network.ApiResponse`
in APK SHA-256 `5eb7dadbff8381d9d6b8e26737a1ce126f9ca900de29bdb964cbed91402710fd`
(evidence `ev_8032f7db3bee685af477fe1b7edf8882643ecba35862228e8b1f95302e5999a6`).
