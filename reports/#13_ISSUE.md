# Issue #13: A failed save closes the editor and loses the changes

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/13
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: lost input
- Affected releases: 1.0.1; in 1.0 these events opened Apple's own screens, so the fault could not be reached
- Last updated: 2026-12-24

## Problem statement

If saving a moved occurrence of a repeating event failed, the error appeared but the editor closed. After Dismiss, the changes were gone. Only Retry could still save them. A failed Delete also closed the detail sheet.

The review expected that no error would appear at all. The UI tests showed otherwise.

## Reproduction and evidence

Reproduced with UI tests on iOS 18.1 and 27.2 simulators, on the code from before the fix. A screenshot from iOS 27.2 shows the error over the calendar, without the editor.

1. Open a moved occurrence and tap Edit.
2. Make the save fail. The UI test uses a calendar store that refuses to write. In daily use, the event can change on another device in the meantime.
3. Tap Save, then Save For This Event Only.

## Affected platforms

- iPhone and iPad.

## Root cause

The alert belonged to the calendar screen in `CalendarRoot`, which was already presenting the sheet. To show the alert, iOS closed the sheet first.

## Fix

- `WriteFailureAlert` now also belongs to the detail sheet and the editor. The calendar shows it only when neither is open.
- Saving from the detail sheet closes the sheet only after the save succeeds, so a failure keeps the changes.
- Retry now waits until the first alert has closed. Otherwise a second failure right away showed no error. The new UI test found this in the first version of the fix.
- If the event changed or was removed elsewhere, the message says so and offers no Retry, because the same draft would be refused again. This text already existed in all nine languages.

## Why no test found it

A unit test checked that the error was stored, but not what happened to the open sheet. No UI test made a save fail.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `ReviewFixTests/testFailedSaveShowsErrorOverEditor` | UI test | Yes |
| `ReviewFixTests/testFailedDeleteShowsErrorOverDetail` | UI test | Yes |
| `ReviewFixTests/testFailedSaveInDetailKeepsChanges` | UI test | Yes |
| `WriteFailureTests/testFailedSaveKeepsDetailsOpenUntilItSucceeds` | app unit test | Yes |
| `WriteFailureTests/testOutdatedDraftOffersNoRetry` | app unit test | Yes |
| `LocalCalendarTests/testMovedOccurrenceSavesOnlyItself`: also checks that an outdated copy is refused | real calendar store, on a disposable simulator | No |

"Old code" means the current code with the fixes switched off, so that the new tests still build. A test marked "No" protects behavior that already worked, or the fix itself.

## Verification done and still open

- The package tests pass, and the app unit tests pass on iOS 18.1 and 27.2 simulators.
- The new UI tests pass on iOS 18.1 and 27.2 simulators.
- The real-store tests pass in a local calendar on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: the bug itself on a real device.

## Known limits

- In a local calendar on iOS 18.1, EventKit gives the new time of a moved occurrence as its original time. Weekspan can't tell that it was moved and opens Apple's screens, so the real-store check of a moved occurrence ran only on iOS 27.2.
- After "The event changed or was removed", the editor stays open with the old copy. The user has to close it and open the event again.
