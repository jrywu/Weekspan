# Issue #28: The middle of the View Invitation row ignores taps

## Current status

- Issue: https://github.com/jrywu/Weekspan/issues/28
- State: **fixed on a branch for 1.0.2, not merged or released yet**
- Classification: action fails
- Affected releases: 1.0.1
- Last updated: 2026-12-25

## Problem statement

In the details of an invitation, the first row says who sent it and has "View Invitation" at the end. A tap between the two texts did nothing. The gap is widest on iPad, where it covers the middle of the row.

## Reproduction and evidence

1. Open the Inbox on an iPad and open an invitation.
2. Tap the middle of the row with "View Invitation".

The existing UI test `testInboxAndHTMLNotes` taps the middle of the row. On an iPad Pro 13-inch simulator with iOS 27.2, nothing opened.

## Affected platforms

- iPad, seen in a simulator with sample data.
- iPhone has the same code. The gap there is small.

## Root cause

A plain SwiftUI button reacts only where its label draws something. The space between the two texts was empty.

## Fix

The whole row now reacts to taps.

## Why no test found it

On iPhone, the middle of the row lies on a text. The iPad test failed earlier, for another reason.

## Regression tests now

| Test | Kind | Failed on the old code? |
|---|---|---|
| `ReviewFixTests/testInvitationRowReactsBetweenItsTexts`: taps between the two texts | UI test | Not run on the old code |
| `ExtendedInteractionTests/testInboxAndHTMLNotes`: taps the middle of the row | UI test | Yes, on iPad |

## Verification done and still open

- Both tests pass on an iPad Pro 13-inch simulator with iOS 27.2, and on iPhone simulators with iOS 18.1 and 27.2.
- The new test also passes on an iPad Pro 13-inch simulator with iOS 18.1.
- Still open: a real device.

## Known limits

None known.
