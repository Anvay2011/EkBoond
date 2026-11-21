# Guide videos

Expected file names (see lib/l10n/guide_content.dart):

- attach_module.mp4
- clean_nozzle.mp4
- change_valve.mp4
- battery.mp4
- safety.mp4

Keep them short (under 60s) and small (under 10 MB each) - they ship inside
the APK and the app is meant to work with no connection on a cheap phone.

Nothing is bundled yet. The guide screen checks at runtime and shows a
"video coming soon" card for any file that is missing, so adding these later
needs no code change beyond swapping the placeholder for a video_player
widget.

This folder is listed as an asset directory in pubspec.yaml, so it must not
be empty - that is the only reason this file exists.
