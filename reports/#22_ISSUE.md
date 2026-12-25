# Issue #22: Wrong times and missing events on days when the clocks change

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/22
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: wrong time, missing events
- Affected releases: 1.0.1, the code is the same in 1.0
- Last updated: 2026-12-24

## Problem statement

- On the day the clocks go forward in New York, + at 14:20 suggested 16:00 instead of 15:00. In autumn it suggested 14:00, which had passed.
- Where the clocks go forward at midnight, such as Chile on 6 September 2026, 3 Days starting on that day showed no timed events on its second and third day.

## Reproduction and evidence

Found by reading the code. The review that found it confirmed the wrong hours and dates with a small date script, outside the app.

## Affected platforms

- iPhone and iPad, in time zones that change their clocks.
- The agenda widget is affected around a change at midnight.

## Root cause

- + added hours to midnight, which is wrong when a day does not have 24 hours.
- A day whose clocks change at midnight starts at 01:00. Adding days to it gave 01:00 on the later days, while their events are filed under 00:00.

## Fix

- + reads the next full hour from the clock.
- `Calendar.dayStart(_:daysFrom:)` gives the real start of a day, and 3 Days now uses it.
- The same date math was also wrong in the hour grid, the week strip, all-day rows, overnight events and the agenda widget around that day. They use the same helper now. This goes further than the issue describes.

## Why no test found it

The tests covered clock changes at 02:00, where the day still starts at 00:00. None created an event with + on such a day.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `TodayTests/testAddOnClockChangeDays`: New York, spring and autumn | app unit test | Yes |
| `TodayTests/testThreeDaysKeepsEventsAfterAMidnightClockChange`: Santiago | app unit test | Yes |
| `MidnightClockChangeTests`: four tests of days, overnight events, widgets and the hour grid | package test | Yes |

"Old code" means the current code with the fixes switched off, so that the new tests still build.

## Verification done and still open

- The package tests pass, and the app unit tests pass on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: the bug itself on a real device.

## Known limits

Checked with calendars set to these zones, not with a device set to them.
