# Issue #20: Widgets show all-day events on the wrong days after changing time zone

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/20
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: wrong date
- Affected releases: 1.0.1, the code is the same in 1.0
- Last updated: 2026-12-24

## Problem statement

After travel, an all-day event could appear on two days in the widgets until Weekspan was opened.

## Reproduction and evidence

Found by reading the code.

1. Have an all-day event on 25 December and open Weekspan in Taipei.
2. Change the time zone to New York.
3. Look at a widget before opening Weekspan. The event is on 24 and 25 December.

## Affected platforms

- Week and agenda widgets on iPhone and iPad.

## Root cause

The widget file stored all-day events as exact moments, without the time zone they were written in.

## Fix

- The file now also names its time zone. When the widget is in another zone, all-day events keep their calendar dates. Timed events stay exact moments.
- Files from 1.0 and 1.0.1 have no zone. They are still read as before, and are replaced the next time Weekspan opens.

## Why no test found it

No test read the widget file in another time zone than the one it was written in.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `WidgetDataTests/testAllDayEventsKeepTheirDatesAfterTravel` | package test | Yes |
| `WidgetDataTests/testFileFromAnEarlierVersionIsReadThenReplaced` | package test | Yes |

"Old code" means the current code with the fixes switched off, so that the new tests still build.

## Verification done and still open

- The package tests pass, and the app unit tests pass on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: the bug itself on a real device. The widgets and the Live Activity were not looked at on a Home Screen or Lock Screen.

## Known limits

- The first widget update after installing 1.0.2 needs Weekspan to be opened once.
- When iOS redraws a widget after a time zone change is up to iOS. It was not checked.
