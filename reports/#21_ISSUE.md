# Issue #21: Canceled meetings appear as the next event

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/21
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: wrong event
- Affected releases: 1.0.1, the code is the same in 1.0
- Last updated: 2026-12-24

## Problem statement

A canceled meeting that the account keeps in the calendar was shown as the next event and could push a real one out of the list.

## Reproduction and evidence

Found by reading the code.

1. Have a canceled meeting that stays in the calendar, as some Exchange accounts do.
2. Look at the next-event widgets or the Next Event Countdown.

## Affected platforms

- Next Events widget, both Lock Screen widgets and the Next Event Countdown.

## Root cause

The widget file dropped the status of each event, and the countdown did not check it.

## Fix

The file now keeps the status. The next-event widgets and the countdown leave out canceled events.

## Why no test found it

The tests of the next event used only confirmed events.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `WidgetDataTests/testCanceledEventsAreNotTheNextEvent` | package test | Yes |
| `NextEventTests/testCanceledEventIsNotTheNextEvent` | app unit test | Yes |

"Old code" means the current code with the fixes switched off, so that the new tests still build.

## Verification done and still open

- The package tests pass, and the app unit tests pass on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: the bug itself on a real device. The widgets and the Live Activity were not looked at on a Home Screen or Lock Screen.

## Known limits

- The calendar, the week widget and the agenda widget still show canceled meetings without a mark, as before.
- After the update, a canceled meeting can stay in the widgets until Weekspan is opened once.
- No Exchange account was used.
