# Issue #11: Next Event Countdown counts to the end of the event, not its start

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/11
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: misleading time
- Affected releases: 1.0.1, the code is the same in 1.0
- Last updated: 2026-12-24

## Problem statement

For an event that had not started, the countdown ran to its end. At 14:00, an event from 15:00 to 16:00 showed two hours instead of one.

## Reproduction and evidence

Found by reading the code.

1. In Settings, turn on Next Event Countdown.
2. At 14:00, have a next event from 15:00 to 16:00.
3. Look at the countdown on the Lock Screen.

## Affected platforms

- iPhone. The setting is off by default.
- Other devices that show Live Activities use the same code. They were not checked.

## Root cause

`NextEventAttributes.ContentState` held only the title and the end time. The start was never sent to the widget.

## Fix

- The start is sent too. The countdown runs to the start, and to the end once the event is in progress.
- The start time appears under the title, or "Now" during the event. "Now" was already translated.
- The start is optional, so an activity started by 1.0.1 can still be read after the update.

## Why no test found it

Only the choice of the event was tested, not what the Live Activity shows.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `NextEventTests/testCountdownRunsToTheStartThenTheEnd` | app unit test | not run yet |
| `NextEventTests/testActivityFromAnEarlierVersionStillDecodes`: guards the update | app unit test | not run yet |

No test has been run yet.

## Verification done and still open

Nothing has been built or run yet.

## Known limits

If iOS has suspended the app when the event starts, the countdown stays at 0:00 until Weekspan is opened. The start time under the title still says when it began, and "Ended" still appears at the end. Changing it on time would need push updates.
