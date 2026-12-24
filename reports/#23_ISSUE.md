# #23 The Inbox opens a moved invitation at its original time

## Current status

Fixed on a branch, not released. Refs #23.

## Problem statement

Opening a moved occurrence of a repeating meeting from the Inbox showed its original date and time instead of the moved ones.

## Reproduction and evidence

1. Receive an invitation to a repeating meeting and have one occurrence moved.
2. Open the Inbox and tap that occurrence.

With an invitation from a local test CalDAV server, the Inbox listed the occurrence at its moved time, 2 January 14:00. The screen that opened showed 1 January, 9 to 10 AM. A moved event in a local calendar showed the same fault.

## Affected platforms

- iOS 27.2, reproduced in an iPhone simulator.
- Not on iOS 18.1: Apple's screen showed the moved time there, checked with a local calendar.
- iPad and the versions between were not checked.

## Root cause

Weekspan passed the right event to Apple's `EKEventViewController`. On iOS 27.2 that screen shows a moved occurrence at its original time. Fetching the event another way, turning editing off or presenting the screen differently made no difference. #8 avoided this screen in the calendar, but not in the Inbox.

## Fix

The Inbox now opens moved occurrences in Weekspan's own invitation details, as it already did with test data. Other events still open in Apple's screen.

## Why no test found it

UI tests use an in-memory calendar, which never opens Apple's screen. The tests with real EventKit calendars did not cover the Inbox.

## Regression tests now

| Test | Failed on the old code |
|---|---|
| `testInboxOpensTheSelectedOccurrence`: a moved occurrence, unmoved occurrences and a single event in a real EventKit calendar | Yes, on iOS 27.2 |

The test needs calendar access and a simulator without a synced account. `src/scripts/test_local_calendar.sh` provides both and now requires this test.

## Verification done and still open

Done:

- All app unit tests pass on iOS 27.2: 41 passed, 1 expected failure, none skipped.
- The local calendar tests pass on iOS 18.1, three runs in a row.
- With the CalDAV invitation, the Inbox details showed the moved time, and Accept was written only to that occurrence.
- Replies to an unmoved occurrence ("Save for This Event Only") and to a single invitation reached the right event. Both use Apple's screen, as before.

Still open: iCloud, Google and Exchange accounts, a physical device, and iPad.

## Known limits

- Apple's reply screen, opened with View Invitation, still shows the original time on iOS 27.2. The reply reaches the moved occurrence.
- A moved event the user organizes no longer offers Edit when opened from the Inbox. It can be edited from the calendar.
- Weekspan's editor also lets an invitee change a moved meeting that someone else organized. That is #24 and is not changed here.
