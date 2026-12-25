# Issue #29: iPad: Add Alert needs a second tap while the keyboard is open

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/29
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: action fails at the first try
- Affected releases: the code is the same in 1.0.1, but the fault was seen only in a test version of 1.0.2
- Last updated: 2026-12-25

## Problem statement

On iPad, after a number was typed for a custom alert, the first tap on Add Alert only closed the keyboard. The alert was added at the second tap. The first tap on a preset, such as "5 minutes before", was lost in the same way.

## Reproduction and evidence

1. On an iPad, open an event and tap Add Alert.
2. Type a number under Custom.
3. Tap Add Alert once.

Seen on an iPad Pro 13-inch simulator with iOS 27.2, both with text typed by the test and with taps on the keys on screen.

## Affected platforms

- iPad with iOS 27.2, in a simulator. iPad with iOS 18.1 was not checked before the fix.
- iPhone is not affected.

## Root cause

The field used the number pad. On iPad, iOS hid that keyboard when the first touch after typing ended, before the app handled the tap. The log shows iOS itself doing this, not Weekspan. Without the keyboard the sheet moves down, so the button was no longer under the finger and the tap was dropped.

With the standard keyboard, the same tap worked. Why iOS treats the number pad differently is not known.

## Fix

On iPad the field now uses the keyboard for numbers and punctuation. It has the same keys as before, and iOS adds a bar for suggestions and a dictation key. iPhone keeps the number pad.

## Why no test found it

`testCustomAlert` did find it, but on iPad it was on the list of known failures.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `ExtendedInteractionTests/testCustomAlert`, unchanged | UI test | Yes, on iPad |
| `ReviewFixTests/testAlertPresetReactsWhileTheKeyboardIsOpen` | UI test | A temporary test with the same steps did, on iPad |

## Verification done and still open

- Both tests pass three times in a row on an iPad simulator with iOS 27.2, and once with iOS 18.1.
- Other places with a text field and a button on the same sheet react to the first tap on iPad with iOS 27.2: Save and All day in the event editor, the video link field, Quick Add, and the city search in the weather settings. Only the custom alert used the number pad.
- Still open: a real iPad.

## Known limits

None known.
