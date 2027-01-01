# Weekspan website

The static website lives in docs. Publish only that directory. English is the default. The other languages use their app locale codes as subdirectories. All navigation uses relative URLs so the project can move without a domain change in the templates.

Run `python3 website/build.py` with Python 3.10 or newer from the project root after editing the translations or templates. It verifies local links. Edit the shared styles directly in `docs/site.css`. Keep the application icon in `docs/icon.png`.

Each language block in content.txt has 23 lines. The first nineteen contain pipe-separated fields for language, navigation, homepage, screenshot labels, widget and support summaries, setup, view selection, work week, time grid, recurring events, calendar visibility, default calendar, color selection, restricted calendars, widgets, widget sizes and Lock Screen shapes, troubleshooting, contact and privacy headings. The final four lines cover privacy. The first pairs the EventKit introduction with the calendar and reminder disclosure, separated by a pipe.

The homepage row ends with the alt text of the App Store badge, which repeats the words on the artwork. `APP_STORE_URL` in build.py holds the link for every badge. The build stops if it is not a full App Store address. Test the link before publishing.

The badges in docs/badges are Apple’s own black artwork, one file per locale. Download replacements from `https://toolbox.marketingtools.apple.com/api/v2/badges/download-on-the-app-store/black/<storefront locale>`, using en-us, zh-tw, zh-cn, ja-jp, ko-kr, de-de, es-es, fr-fr and pt-br. Do not edit, recolor or stretch them. Follow [Apple’s badge guidelines](https://developer.apple.com/app-store/marketing/guidelines/): at least 40 px high on screen, with clear space of a quarter of the height.

Getting Started is a standalone first-run walkthrough at the existing quick-start URL. Its row holds six steps as pairs of a title and text: install the app, allow full calendar access, choose days, choose hours, add an event and go further. build.py adds the App Store badge to step one and the widget, calendar and guide links to step six. The days, hours and event steps reuse presets.png, settings.png and span.png from each locale. Use the app’s localized labels for every button and menu. The user guide covers views, settings, calendars and widgets. Keep the setup steps short and put examples and exceptions in the guide.

The illustrated view selector reads layouts.txt and uses the app’s localized labels. Each block contains a locale and two headings, two device notes, six view descriptions in the order used by the app, the symbol explanations in the order of the controls in build.py, the name of the share button with four notes about it, and four time grid notes. The guide lists the share button before Settings, as in the app. Its name must match the app’s “Share Availability” label, and the build stops if it does not. Keep the sentences aligned across locales.

Check each of the six view selectors on a phone and a wide screen. Verify that the description, two captions and both full-size links change together. In a desktop browser, tab to the view selector and use the arrow keys. Check that Week opens by default, and that the images stack on narrow screens.

The Settings page reads settings.txt. Each language block has two lines. The first contains the locale and three instructions for choosing weekdays. The second contains notes on the default view, language, weather, theme, countdown and version. Labels and presets come from the app’s translations. Capture settings.png, presets.png and custom.png on both devices for every language. Start with Monday–Friday, open Custom, turn Saturday on and Monday off. Verify the result shows Tuesday through Saturday and the enabled Done button.

Before publishing, review each translation and compare permissions, weather disclosures and retention with the current release. Test the language menu from a subpage, narrow screens, light and dark themes, and the support email subject. Use fictional examples only. Support email links identify the product, topic and language. Keep user correspondence and private attachments out of public issues.

The Events page reads events.txt. Each block has a heading line and five lines of facts, one fact per `|` field: new event, reminder, edit, details and map card. `{Name}` inserts the app's label for that key. In content.txt, `¶` separates the facts of the two calendar color sections.

## Screenshots

The Events and Calendars pages also use newevent.png, editevent.png, eventdetails.png, colors.png and colorpicker.png in both device folders.

Use Weekspan's simulator interface with fictional calendar fixtures. For each locale, supply day.png, threeDay.png, span.png, month.png, year.png and agenda.png under both docs/images/<locale>/phone and docs/images/<locale>/tablet. Use portrait screenshots at 1320 × 2868 and 2064 × 2752 pixels respectively. Keep user captures, raw test output and full submission bundles private. Check the site in both appearances and open each screenshot at full size.

For each locale, include the simulator renders in docs/images/<locale>/widgets. Use the production SwiftUI views with synthetic events and 16 points of padding at 3× scale. Capture Work Week (week.png, 1092 × 1146), Today’s Agenda (agenda.png, 1092 × 510) and Next Events (next.png, 510 × 510). The gallery uses the widget extension’s localized names.

Keep docs/license.txt identical to the repository LICENSE.
