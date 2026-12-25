# Issue #26: Turning off All Day saves the wrong times

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/26
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: wrong times in the calendar
- Affected releases: 1.0.1. 1.0 was not checked.
- Last updated: 2026-12-24

## Problem statement

Turning off All day and choosing times saved the event from 00:00 to 23:59:59 instead.

## Reproduction and evidence

Reproduced with a real-store test on an iOS 27.2 simulator:

1. Take an all-day event.
2. Turn off All day, choose 22:00 to 02:00 and save.
3. The saved event runs from 00:00 to 23:59:59 of the next day.

## Affected platforms

- iPhone and iPad. From the code, only a moved occurrence of a repeating event is affected. Other events are edited on Apple's own screen.

## Root cause

`LiveEventStoreClient` set the times while the event was still all-day. EventKit then drops the time of day.

## Fix

All day is now set before the start and end.

## Why no test found it

No test changed an all-day event to a timed one in the real store.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `LocalCalendarTests/testAllDayAndMultiDayEvents`: both directions, also with new days in the same save | real calendar store, on a disposable simulator | Yes |

"Old code" means the current code with the fixes switched off.

## Verification done and still open

- The package tests pass.
- The real-store tests pass in a local calendar on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: a real device and a synced calendar account.

## Known limits

The test uses a single event, not a moved occurrence in the editor.
