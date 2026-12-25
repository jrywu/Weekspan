# Issue #15: Retry can save an old change that was dismissed earlier

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/15
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: unwanted write to the calendar
- Affected releases: 1.0.1; in 1.0 these events opened Apple's own screens, so the fault could not be reached
- Last updated: 2026-12-24

## Problem statement

After a failed save, the unsaved change was kept even when the error was dismissed. Retry on a later, unrelated error saved that old change.

## Reproduction and evidence

Found by reading the code.

1. Have the save of a moved occurrence fail, and dismiss the error.
2. Drag another event and have that move fail.
3. The error offers Retry, which would save the dismissed change.

## Affected platforms

- iPhone and iPad.

## Root cause

`clearWriteFailure()` in `WeekViewState` cleared the message but not `failedDraft`. Only a successful save cleared it.

## Fix

The error and its draft are now set and cleared together. Only a failed save can be retried, and only while its own error is on screen. A failed move or delete offers no Retry.

## Why no test found it

The existing test checked one failed save, not a second failure of another kind.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `WriteFailureTests/testRetryBelongsOnlyToTheErrorOfThatSave` | app unit test | Yes |
| `ReviewFixTests/testFailedMoveDoesNotOfferAnEarlierDraft` | UI test | Yes |

"Old code" means the current code with the fixes switched off, so that the new tests still build.

## Verification done and still open

- The package tests pass, and the app unit tests pass on iOS 18.1 and 27.2 simulators.
- The new UI tests pass on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: the bug itself on a real device.

## Known limits

A failed move has no Retry button. The event goes back to its old time and can be dragged again.
