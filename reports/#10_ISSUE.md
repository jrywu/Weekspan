# Issue #10: The + button can choose the wrong day for a new event

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/10
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: wrong date
- Affected releases: 1.0.1, the code is the same in 1.0
- Last updated: 2026-12-24

## Problem statement

A new event could start on a day that was neither today nor in view:

- after a night in the background, + chose yesterday, and Day view still showed it;
- after scrolling Month to another month and back, + chose a date from the middle of the month.

## Reproduction and evidence

Found by reading the code.

1. Open Weekspan on Monday in Week view and leave it in the background.
2. Open it on Tuesday while iOS still has it in memory.
3. Tap +. The new event is set to Monday.

## Affected platforms

- iPhone and iPad.

## Root cause

+ used `weekAnchor` in `WeekViewState`, the date of the last navigation. Reopening the app reloaded the events but left that date alone, and Month sets it to the middle of the screen.

## Fix

- When the app reopens on a new day, `WeekViewState.returnToToday()` shows today, but only if the old today was still on screen. Any other date the user went to stays.
- + uses today when it is on screen, otherwise the first visible day. Month now records which weeks are on screen.
- A widget link still opens the date it names.

## Why no test found it

The tests always used the real current date and a new state, so no test could cross midnight. `WeekViewState` now takes its clock as a parameter.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `TodayTests/testReopeningOnANewDayReturnsToToday`: all six views | app unit test | Yes |
| `TodayTests/testReopeningInANewMonthMovesTheOverview` | app unit test | Yes |
| `TodayTests/testAddUsesTodayInViewOtherwiseFirstVisibleDay` | app unit test | Yes |
| `TodayTests/testAddAfterScrollingMonth` | app unit test | Yes |
| `TodayTests/testReopeningKeepsADateTheUserChose`: guards the fix itself | app unit test | No |

"Old code" means the current code with the fixes switched off, so that the new tests still build. A test marked "No" protects behavior that already worked, or the fix itself.

## Verification done and still open

- The package tests pass, and the app unit tests pass on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: the bug itself on a real device.

## Known limits

- On a Saturday in a Monday to Friday week, today has no column. + still uses today, not the past Monday.
- In Month, "first visible day" means the first visible day of the month in the heading, not a dimmed day of the month before.
- If the app stays open in front across midnight, it does not move by itself.
