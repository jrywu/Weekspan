# Map directions release test plan

## Historical prototype results — build 8

These results describe the old provider menu prototype from build 8. They do not verify the current one-tap directions flow.

- Trial: iOS 18.1, iPhone 16 Plus Simulator.
- Baseline checks: 2/2 passed.
- Build 8 prototype checks: 5/5 passed.
- Apple Maps opened from the provider menu.
- The old Google Maps web fallback opened in Safari.
- Launching the installed Google Maps app was not verified.
- Exact coordinate pin placement was not verified.

## Current directions behavior

- Tapping Map opens the directions planner directly, with no provider menu and no origin supplied.
- Google Maps is the default when installed. Settings offers Apple Maps and Google Maps while Google Maps is installed, and saves an explicit choice, including a choice matching the current default.
- When Google Maps is absent, Settings hides the Map App section and events open Apple Maps, even if Google Maps was previously selected. The saved Google Maps choice is used again when the app is installed later.
- A Google Maps launch failure falls back to Apple Maps directions.
- Valid event coordinates take priority over a sanitized address. Blank and link-only locations have no Map action.
- EventKit's native Edit and Done controls remain available.

## Device checks for this candidate — not yet run

On a supported iPhone and iPad, verify:

- With Google Maps installed, Settings shows both providers and defaults to Google Maps; choosing Apple Maps and choosing the current default each persist after relaunch.
- With Google Maps removed, the Map App section is absent with no empty section, and event directions open Apple Maps. Reinstall Google Maps and verify a saved Google Maps choice returns.
- Plus code `2HM7+6X Taipei`, an address containing `&` and `#`, an event with coordinates, a blank location, and a link-only location.
- If Google Maps is selected and its launch fails, Apple Maps opens with the same destination.
- Map sits beside Edit, and EventKit's native Edit and Done controls still work.

## Release record

- Marketing version: 1.0.4 for the app and widget.
- Expected Xcode Cloud build number: 10.
