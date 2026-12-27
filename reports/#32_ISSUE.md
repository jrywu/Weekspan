# Issue #32: Week view leaves out today on a weekend, and the current time is missing while swiping

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/32
- State: Week view change under verification for 1.0.3
- Classification: today is missing, and a change in behavior
- Affected releases: 1.0.1 and 1.0.2
- Last updated: 2026-12-26

## Problem statement

With 5 or 6 days in Week view, today can be a hidden day. Then it was not on screen after opening the app or tapping Today. During a swipe its column passed by, but the red time beside the grid was missing.

## Expected behavior

For 5- and 6-day Week views, Week starts with today and shows the following days in calendar order when today falls on a regional weekend or outside the chosen days. The column count stays fixed so the user’s choice of text size carries over. For a Saturday–Sunday weekend:

| Today | 5 days | 6 days |
|---|---|---|
| Saturday | Sat, Sun, Mon, Tue, Wed | Sat, Sun, Mon, Tue, Wed, Thu |
| Sunday | Sun, Mon, Tue, Wed, Thu | Sun, Mon, Tue, Wed, Thu, Fri |

- A swipe forward shows the normal coming week, although some days repeat. A swipe back shows the normal past week.
- On Monday, the normal week returns when Monday is a chosen weekday.
- Whenever today is on screen, also during a swipe, it has the red circle, the red time and the line.
- With 7 days, the usual calendar week stays in place at rest. The current time still follows today's column during a swipe.

## Reproduction and evidence

1. In Settings, set Days in Week View to Monday–Friday.
2. On a Saturday or Sunday, open Week view and tap Today.
3. Swipe slowly to the neighboring week, keeping a finger on the screen.

Seen on an iPhone simulator with iOS 27.2: Saturday and Sunday with 5 days, and Sunday with 6 days. At rest, today was missing. During a swipe, today had its red circle and the line, but not the red time. With 7 days, only the swipe was wrong: the time appeared after the week had settled, and stayed after today had left.

## Affected platforms

- iPhone and iPad. Both use the same code.

## Root cause

- Week view showed the chosen days of the calendar week that contains today, even when today was not one of them.
- The hour labels stay in place during a swipe. They looked for today only in the week the swipe started from.

## Fix

- The week that starts with today is one more page between the normal weeks before and after it. It is shown when today is on the weekend or is not a chosen day.
- The time beside the grid now appears and disappears with today's column.
- At midnight, an open five- or six-day Week view moves to the new day if the previous day was on screen.

## Why no test found it

The tests for hidden days used dates far from today, and nothing checked the current time during a swipe.

## Regression tests now

- WeekViewKit checks when a column enters and leaves the viewport in both swipe directions.
- App tests cover the four Saturday and Sunday layouts, custom weekdays and week starts, Monday reset, clock changes, event loading and moves, and the availability range. Snapshot assertions check the date circle, time capsule and line in light, dark and short layouts.
- UI tests check the exact order and count of visible date headers at rest, both swipe directions, and the Today button. They compare column dimensions with a weekday at the same text setting, including larger text.

## Verification done and still open

- WeekViewKit passed all 138 tests.
- On an iPhone simulator with iOS 27.2, the app built and all 16 Today tests passed. The date circle, time capsule and strong current-time line passed the snapshot checks during a swipe, and the existing hidden-day swipe UI test passed.
- The 1.0.3 build 8 iPhone UI test passed all four weekend layouts, including larger text, exact date counts and order, both swipe directions, and returning through Today.
- With Share Availability open, both simulated midnight transitions updated the preview and Week for the new day. The Friday transition opened Saturday first, and the Sunday transition restored the normal Monday–Friday layout.
- All 16 additional iPhone interaction tests passed. In an isolated build with the today-first layout and time-gutter fixes disabled, all three targeted regression tests failed as expected.
- On iOS 18.1, all 18 targeted app tests and both weekend and hidden-day UI tests passed.
- On iPad with iPadOS 27.2, 70 app tests and all 18 related UI tests passed. The 12 opt-in local EventKit tests were skipped.

## Known limits

- Agenda and the week widget still show the chosen days of the calendar week.
