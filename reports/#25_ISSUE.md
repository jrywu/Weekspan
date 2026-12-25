# Issue #25: Moving a weekly event to another weekday with All Future Events moves only one event

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/25
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: wrong dates in the calendar
- Affected releases: 1.0.1. 1.0 was not checked.
- Last updated: 2026-12-24

## Problem statement

When a repeat rule names its weekday, dragging one event to another weekday with All Future Events moved only that event. The later ones stayed on the old weekday, but took the new time.

## Reproduction and evidence

Reproduced with a real-store test on an iOS 27.2 simulator:

1. Create a weekly series of four on Thursdays, with a rule that names Thursday.
2. Move the second event to Friday, one hour later, for all future events.
3. The second event is on Friday. The third and fourth are still on Thursday, one hour later.

## Affected platforms

- iPhone and iPad, for series whose rule names its days. Rules without named days moved correctly.

## Root cause

`LiveEventStoreClient.move` changed the start of the event but not its repeat rule.

## Fix

- If a weekly rule names one weekday, it changes to the new weekday in the same save. This includes every second week.
- If a rule names several weekdays, a day of the month or a weekday of the month, it is unclear which days should change. A move to another day for all future events is then refused with "Only this occurrence can be moved.", and nothing changes. This text already existed in all nine languages.
- Moving only the time still works for all of these rules.
- The series is split on its old day first, and the day changes after that, all in one commit. On iOS 18.1, EventKit otherwise lost the last event, or let the series repeat without end when its last event was moved.

## Why no test found it

The real-store tests moved single occurrences, but never a whole series to another day.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `LocalCalendarTests/testMovingAllFutureEvents`: rules with and without a named weekday | real calendar store, on a disposable simulator | Yes |
| `LocalCalendarTests/testMovingAllFutureEventsWithNamedDays`: nine rules (daily, weekly, every second week, monthly), five moves each | real calendar store, on a disposable simulator | Yes |

"Old code" means the current code with the fixes switched off.

## Verification done and still open

- The package tests pass.
- The real-store tests pass in a local calendar on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: a real device and a synced calendar account.

## Known limits

- The message does not say why the move is refused. A clearer text would need nine translations.
- The day is compared in the time zone of the event. If that differs from the device, a move within one day on screen can be a move to another day for the event.
- Yearly rules use the same check but were not tested.
