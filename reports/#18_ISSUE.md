# Issue #18: Widgets stay "Out of date" after opening the app

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/18
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: wrong warning
- Affected releases: 1.0.1, the code is the same in 1.0
- Last updated: 2026-12-24

## Problem statement

Correct widgets kept the "Out of date" label even after Weekspan was opened. It went away only when an event or the week changed.

## Reproduction and evidence

Found by reading the code.

1. Leave the events of this and next week unchanged for more than 24 hours.
2. Open Weekspan and return to the Home Screen.

## Affected platforms

- All Weekspan widgets on iPhone and iPad.

## Root cause

`RefreshCoordinator.refresh` returned early when nothing had changed, before it recorded the time of the check.

## Fix

A check without changes now records its time. The widgets reload only if they could be showing the label, so opening the app often does not cause extra reloads.

## Why no test found it

`WidgetRefreshTests` expected "no change" in this case, but did not look at the recorded time.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `WidgetDataTests/testRefreshWithoutChangesClearsOutOfDate` | package test | Yes |

"Old code" means the current code with the fixes switched off, so that the new tests still build.

## Verification done and still open

- The package tests pass, and the app unit tests pass on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: the bug itself on a real device. The widgets and the Live Activity were not looked at on a Home Screen or Lock Screen.

## Known limits

Widgets still learn about changes made in other apps only when Weekspan runs.
