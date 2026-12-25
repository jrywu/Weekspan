# #24 Changes to a moved meeting organized by someone else can seem saved but are lost

## Current status

Fixed on a branch, not released. Refs #24.

## Problem statement

Weekspan offered full editing for a moved occurrence of a meeting that someone else organizes. A new time was reported as saved but was not kept, and a new title was sent to the calendar server.

## Reproduction and evidence

1. Receive an invitation to a repeating meeting in which the organizer moved one occurrence.
2. Open that occurrence from the calendar and tap Edit.
3. Change the time and save.

Seen with real EventKit invitations from a local test CalDAV server: EventKit reported success for the new time, but the old time stayed.

## Affected platforms

- Weekspan 1.0.1 on iOS 27.2, seen in an iPhone simulator.
- On iOS 18.1 these occurrences open in Apple's screens, but dragging uses Weekspan's own save (found by reading the code).

## Root cause

Weekspan's editor and save checked only whether the calendar is writable, not who organizes the meeting.

## Fix

- For such an occurrence, only the alert can be changed. The editor shows the other fields locked, with one line that says why. The details show Show As as plain text.
- The save writes only the alert. It refuses a draft in which anything else differs, instead of dropping the change silently.
- Dragging is refused with the same explanation.
- On iOS 18.1, EventKit does not keep the original date, so the move is recognized by the date in the event's ID.

Who counts as the organizer:

| EventKit reports | Editing |
|---|---|
| The user is the organizer | Full |
| No organizer | Full |
| An organizer not marked as the current user | Alert only |

The last row includes unclear cases, such as an organizer address that iOS does not link to the user's account. Losing an edit silently is worse than having to use the organizer's calendar app.

## Why no test found it

No test edited an event with an organizer. Local test calendars cannot contain one, because EventKit does not let apps set it.

## Regression tests now

"Failed on the old code" means with the new rule switched off.

| Test | Failed on the old code |
|---|---|
| `testOnlyMovedOccurrencesOfOthersAreLimitedToAlerts`: who counts as the organizer | Yes |
| `testMovedOccurrenceIsRecognizedByItsID`: the dates iOS 18.1 reports | Yes |
| `testSavingSomeoneElsesMovedMeetingWritesOnlyTheAlert`: 11 other fields and a move are refused, the alert is saved | Yes |
| `testRejectedMovesExplainWhyAndPreserveDates`: a refused drag explains why | Yes |
| `testMovedInvitationAllowsOnlyAlertChanges`: locked editor, alert saved | Yes |
| `testMovedInvitationCannotBeDragged` | Yes |
| `testOwnMovedMeetingKeepsFullEditing`: user as organizer, and no organizer | No, it guards unchanged behavior |

These tests use the in-memory calendar, which shares the rule with the real one but has its own save.

## Verification done and still open

Done on iOS 27.2 (iPhone simulator) unless noted:

- All 114 package tests pass on the Mac.
- App unit tests: 41 passed, 1 known expected failure, none skipped.
- 9 UI tests for moved events, invitations, dragging and Show As pass.

iOS 18.1, one run each, no failures:

- The 2 new UI tests, which use sample data.
- `testRejectedMovesExplainWhyAndPreserveDates` and the 7 local calendar tests. Local calendars cannot hold a meeting from another organizer, so these do not try the real save for one.

Real save with synced invitations, iOS 27.2, one run against a local test CalDAV server. The temporary probe is not in the repo:

| Moved occurrence | New location | Drag | Alert | Sent to the server |
| --- | --- | --- | --- | --- |
| Someone else organizes | Refused | Refused | Saved | The alert; title, place, time and reply status unchanged |
| The user organizes | Saved | Saved | Saved | All three changes |

Delete on a moved, unanswered occurrence that someone else organizes:

- Only that occurrence disappeared; the other four stayed.
- iOS sent one update of the series, without the moved occurrence and with its original date as an exception (`EXDATE`).
- The update contained no decline: the reply status stayed `NEEDS-ACTION`. No separate message to the organizer was sent.

Still open:

- A synced invitation on iOS 18.1, and Delete on an invitation that was already accepted.
- iCloud, Google and Exchange accounts, a physical device and iPad.

## Known limits

- Only moved occurrences are covered. Dragging an unmoved meeting that someone else organizes is unchanged.
- Delete is still offered for these occurrences and is unchanged. It removes the occurrence for the user without declining it. Whether the organizer is told depends on the calendar server; the test server does not pass anything on.
