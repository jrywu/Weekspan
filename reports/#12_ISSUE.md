# Issue #12: Next-event widgets show the time without the day

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/12
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: misleading time
- Affected releases: 1.0.1, the code is the same in 1.0
- Last updated: 2026-12-24

## Problem statement

The Next Events widget and the rectangular Lock Screen widget showed only a time, even for an event several days away. On Friday evening, "9:00" for Monday looked like the next morning.

## Reproduction and evidence

Found by reading the code.

1. On Friday evening, have no more events until Monday at 09:00.
2. Look at the Next Events widget or the rectangular Lock Screen widget.

## Affected platforms

- Next Events widget and rectangular Lock Screen widget.
- Not affected: the week and agenda widgets, which show dates.

## Root cause

Both views in `UpcomingWidgetContent.swift` showed `event.start` with the time style only, although the list can reach more than a week ahead.

## Fix

- Today: the time only, as before.
- Within six days: the weekday and time.
- Further away: the date and time, because the weekday could be mistaken for this week's.

iOS formats these in the chosen language, so there is no new text to translate.

## Why no test found it

The layout test drew the widgets only with events of the next few hours, and compared nothing about the time shown.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `UpcomingWidgetTests/testEventsOnOtherDaysNameTheDay` | package test | Yes |

"Old code" means the current code with the fixes switched off, so that the new tests still build.

## Verification done and still open

- The package tests pass, and the app unit tests pass on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: the bug itself on a real device. The widgets and the Live Activity were not looked at on a Home Screen or Lock Screen.

## Known limits

The circular Lock Screen widget still shows only a countdown.
