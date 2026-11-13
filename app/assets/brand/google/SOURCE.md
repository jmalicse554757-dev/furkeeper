# Google "G" mark

Source: Google's official Sign in with Google branding assets,
https://developers.google.com/identity/branding-guidelines (signin-assets.zip,
"Android + Web / PNG @1x–@4x / Light / Theme=Light, Show text=No, Shape=Square").

The PNGs are copied unchanged (1x = 40×40 dp tile, G at 10–30 dp).
`ui/core/google_button.dart` shows only the centre 20×20 dp through a clip, so the
G keeps Google's fixed size and colors on a white background, as the guidelines
require. Don't recolor, resize, crop the files or redraw the G.

Only `g_light.png` (and its 2.0x/3.0x/4.0x variants) is bundled; this note isn't.
