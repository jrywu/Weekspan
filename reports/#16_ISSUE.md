# Issue #16: Editing an untitled moved event renames it "(No title)"

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/16
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: unwanted write to the calendar
- Affected releases: 1.0.1; in 1.0 these events opened Apple's own screens, so the fault could not be reached
- Last updated: 2026-12-24

## Problem statement

Saving any change to a moved occurrence without a title wrote the placeholder "(No title)" into the calendar as its title.

## Reproduction and evidence

Found by reading the code.

1. Create a repeating event without a title and move one occurrence.
2. Open that occurrence, change only its alert and save it.

## Affected platforms

- iPhone and iPad.

## Root cause

`EventKitFields` replaces an empty title with "(No title)" for display. The editor and the store treated that text as the real title.

## Fix

- The store never writes the placeholder. It leaves the stored title alone.
- The editor shows an empty title field for such an event, and other changes can be saved without entering a title.

## Why no test found it

A test checked that the placeholder is shown, but not what is saved. The live tests used only events with titles.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `EventStoreMappingTests/testEmptyTitleFallsBackToPlaceholder`: extended | package test | Yes |
| `ReviewFixTests/testUntitledOccurrenceStaysUntitled` | UI test | Yes |
| `LocalCalendarTests/testUntitledOccurrenceIsNotGivenAName` | real calendar store, on a disposable simulator | Yes |

"Old code" means the current code with the fixes switched off, so that the new tests still build.

## Verification done and still open

- The package tests pass, and the app unit tests pass on iOS 18.1 and 27.2 simulators.
- The new UI tests pass on iOS 18.1 and 27.2 simulators.
- The real-store tests pass in a local calendar on iOS 18.1 and 27.2 simulators.
- On the combined code for 1.0.2, all package tests, app unit tests and UI tests that run on an iPhone pass on an iOS 27.2 simulator.
- Still open: the bug itself on a real device.

## Known limits

- In a local calendar on iOS 18.1, EventKit gives the new time of a moved occurrence as its original time. Weekspan can't tell that it was moved and opens Apple's screens, so the real-store check of a moved occurrence ran only on iOS 27.2.
- Events that 1.0.1 already renamed keep the text "(No title)". It can be replaced with a real title, but Weekspan can't clear it.
- The placeholder on screen is still English in every language.
