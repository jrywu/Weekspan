# Weekspan website

The static website lives in docs. Publish only that directory. English is the default. The other languages use their app locale codes as subdirectories. All navigation uses relative URLs so the project can move without a domain change in the templates.

Run `python3 website/build.py` with Python 3.10 or newer from the project root after editing the translations or templates. It verifies local links. Edit the shared styles directly in `docs/site.css`. Keep the application icon in `docs/icon.png`.

Each language block in content.txt has 14 lines. The first ten contain pipe-separated fields for language, navigation, homepage, screenshot labels, guide summaries, setup, widgets, troubleshooting, contact and privacy headings. The final four lines contain one privacy paragraph each.

Before publishing, review each translation and compare permissions, weather disclosures and retention with the current release. Test the language menu from a subpage, narrow screens, light and dark themes, and both email subjects. Use fictional examples only. Support email links identify the product, topic and language. Keep user correspondence and private attachments out of public issues.

## Screenshots

Use Weekspan's simulator interface with fictional calendar fixtures. For each locale, supply the iPhone week and three-day images and iPad week and month images in docs/images using the existing filenames. Keep user captures, raw test output and full submission bundles private. Check the site in both appearances and open each screenshot at full size.

Keep docs/license.txt identical to the repository LICENSE.
