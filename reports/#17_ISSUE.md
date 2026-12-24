# Issue #17: Agenda: an overnight event cannot be deleted from its second day

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/17
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: action fails
- Affected releases: 1.0.1, the code is the same in 1.0
- Last updated: 2026-12-24

## Problem statement

In Agenda, swiping to delete an event that crosses midnight worked on its first day, but not on its second. "Couldn’t save your changes." appeared and the event stayed.

## Reproduction and evidence

Found by reading the code.

1. Create an event from 22:00 to 02:00.
2. In Agenda, find it under the second day.
3. Swipe left and tap Delete.

## Affected platforms

- iPhone and iPad.

## Root cause

The row passed a copy of the event cut at midnight. Its start did not match the real event, so the safety check refused it. No wrong event was deleted.

## Fix

Agenda now looks up the whole event before deleting, as opening and dragging already did. The safety check is unchanged.

## Why no test found it

The Agenda delete test used an event within one day.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `WriteFailureTests/testOvernightEventIsDeletedFromItsSecondDay` | app unit test | Yes |
| `ReviewFixTests/testOvernightEventDeletesFromSecondDayInAgenda` | UI test | Yes |
| `LocalCalendarTests/testAllDayAndMultiDayEvents`: checks that the store still refuses the cut copy | real calendar store, on a disposable simulator | No |

"Old code" means the current code with the fixes switched off, so that the new tests still build. A test marked "No" protects behavior that already worked, or the fix itself.

## Verification done and still open

- The package tests pass, and the app unit tests pass on iOS 18.1 and 27.2 simulators.
- The new UI tests pass on iOS 18.1 and 27.2 simulators.
- The real-store tests pass in a local calendar on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: the bug itself on a real device.

## Known limits

None known.
