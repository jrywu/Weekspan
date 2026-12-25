# Issue #19: Events created with Shortcuts do not appear in the widgets

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/19
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: missing event
- Affected releases: 1.0.1, the code is the same in 1.0
- Last updated: 2026-12-24

## Problem statement

An event made with the Create Weekspan Event action was saved, but the widgets did not show it until Weekspan was opened.

## Reproduction and evidence

Found by reading the code.

1. Close Weekspan completely.
2. Run a shortcut with Create Weekspan Event for later today.
3. Look at a Weekspan widget.

## Affected platforms

- All Weekspan widgets on iPhone and iPad.

## Root cause

`CreateEventIntent` asked the widgets to reload, but only the visible app updated the file they read.

## Fix

The action now updates that file itself, with the saved week and hidden-calendar settings, and then reloads the widgets. No background refresh and no new capability were added.

## Why no test found it

The Shortcuts action had no tests.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `CreateEventIntentTests/testShortcutUpdatesTheWidgetFile` | app unit test | Yes |
| `CreateEventIntentTests/testShortcutFallsBackToTheSystemDefaultCalendar`: existing behavior | app unit test | No |
| `CreateEventIntentTests/testShortcutWithoutFullAccessCreatesNothing`: existing behavior | app unit test | No |

"Old code" means the current code with the fixes switched off, so that the new tests still build. A test marked "No" protects behavior that already worked, or the fix itself.

## Verification done and still open

- The package tests pass, and the app unit tests pass on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: the bug itself on a real device. The widgets and the Live Activity were not looked at on a Home Screen or Lock Screen.

## Known limits

- The action does not update a running Next Event Countdown.
- The tests call the code behind the action. They do not run it from the Shortcuts app.
