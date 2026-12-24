# #14 Moved invitations have no reply buttons when opened from the calendar

## Current status

Fixed on a branch, not released. Refs #14.

## Problem statement

When the organizer moves one occurrence of a repeating meeting, opening that occurrence from the calendar showed no way to accept, answer maybe or decline.

## Reproduction and evidence

1. Receive an invitation to a repeating meeting.
2. The organizer moves one occurrence.
3. Tap that occurrence in the calendar.

A UI test with a simulated moved invitation fails on the old code with "Missing "View Invitation" Button".

## Affected platforms

- Weekspan 1.0.1 on iOS 27.2, reproduced in an iPhone simulator with simulated data.
- On iOS 18.1, with a local calendar, EventKit does not keep the original date of a moved occurrence. Weekspan then opens Apple's screen, so this fault is not expected there (found by reading the code and checking the dates EventKit returns).
- iPad and the versions between were not checked.

## Root cause

Since #8, moved occurrences open in Weekspan's own event details, because Apple's screen shows them at their original time. Those details had no invitation section.

## Fix

The invitation section, with its View Invitation button, is now shared by both of Weekspan's detail views. View Invitation opens Apple's screen, which has the reply buttons. EventKit has no public call to set a reply. The button is disabled while the details have unsaved changes, because replying closes them.

## Why no test found it

UI tests covered moved events and invitations separately, but not a moved invitation.

## Regression tests now

| Test | Failed on the old code |
|---|---|
| `testMovedInvitationReplyFromCalendar`: accept, maybe and decline from the calendar; another meeting in the test data keeps its status | Yes |

## Verification done and still open

Done:

- The new test passes on iOS 27.2 and iOS 18.1 simulators.
- 13 existing UI tests for invitations, moved events, repeating events, alerts and editing pass on iOS 27.2.
- With real EventKit invitations from a local test CalDAV server (iOS 27.2), Decline from the moved occurrence's details was written only to that occurrence. The series kept its status and the occurrence kept its moved time.

Still open: iCloud, Google and Exchange accounts, a physical device, and iPad.

## Known limits

- On iOS 27.2, Apple's reply screen still shows the original date and time of a moved occurrence. The reply reaches the moved occurrence. Weekspan's details show the right time before that screen opens.
- Weekspan's editor lets an invitee change a moved meeting. In the CalDAV test, a new title was sent to the server, while a new time was reported as saved but not kept. That is #24 and is not changed here.
