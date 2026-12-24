# Issue #13: No error is shown when saving a moved repeating event fails

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/13
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: missing error message
- Affected releases: 1.0.1; in 1.0 these events opened Apple's own screens, so the fault could not be reached
- Last updated: 2026-12-24

## Problem statement

If saving a moved occurrence of a repeating event failed, the editor stayed open without a message. A failed Delete in the detail sheet behaved the same way.

## Reproduction and evidence

Found by reading the code. Not reproduced yet.

1. Open a moved occurrence and tap Edit.
2. Make the save fail. The UI test uses a calendar store that refuses to write. In daily use, the event can change on another device in the meantime.
3. Tap Save, then Save For This Event Only.

## Affected platforms

- iPhone and iPad.

## Root cause

The alert belonged to the calendar screen in `CalendarRoot`, which was already presenting the sheet.

## Fix

- `WriteFailureAlert` now also belongs to the detail sheet and the editor. The calendar shows it only when neither is open.
- Saving from the detail sheet closes the sheet only after the save succeeds, so a failure keeps the changes.
- If the event changed or was removed elsewhere, the message says so and offers no Retry, because the same draft would be refused again. This text already existed in all nine languages.

## Why no test found it

A unit test checked that the error was stored, but not that it appeared. No UI test made a save fail.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `ReviewFixTests/testFailedSaveShowsErrorOverEditor` | UI test | not run yet |
| `ReviewFixTests/testFailedDeleteShowsErrorOverDetail` | UI test | not run yet |
| `ReviewFixTests/testFailedSaveInDetailKeepsChanges` | UI test | not run yet |
| `WriteFailureTests/testFailedSaveKeepsDetailsOpenUntilItSucceeds` | app unit test | not run yet |
| `WriteFailureTests/testOutdatedDraftOffersNoRetry` | app unit test | not run yet |
| `LocalCalendarTests/testMovedOccurrenceSavesOnlyItself`: also checks that an outdated copy is refused | real calendar store, on a disposable simulator | not run yet |

No test has been run yet.

## Verification done and still open

Nothing has been built or run yet.

## Known limits

After "The event changed or was removed", the editor stays open with the old copy. The user has to close it and open the event again.
