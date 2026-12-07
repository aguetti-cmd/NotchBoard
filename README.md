# NotchBoard 2

A native macOS notch panel: Apple Music, today's agenda and reminders, weather,
and local Claude Code usage. Rebuilt from scratch on 2026-11-16. The v1 code is
not reused.

## Run it

```bash
./scripts/build-app.sh --install     # builds, signs ad hoc, copies to /Applications
open /Applications/NotchBoard.app
```

Hover the notch to open the panel. Move away and it closes. The pin button in
the panel header, or **Keep Open** in the menu bar icon, holds it open.

On a Mac without a notch (the mini), a black pill sits at the top centre of
the main display instead.

Tests (pure logic only):

```bash
swift test
```

## Appearance

Settings, Appearance, **Panel**: Black, Smoke or Glass. Smoke is the default.
The closed notch is always solid black, whatever the setting.

- **Black**: solid black, a faint 1 pt edge, and wells lifted slightly
  (white 0.055) so the cards still read as separate areas.
- **Smoke** and **Glass**: one Liquid Glass shell, the regular (frosted)
  variant (macOS 26+; older systems fall back to a blur material). Nothing
  is drawn over the glass rim: the system's own specular edge and lensing
  are what make it look like glass. Glass is the bare material, so the
  desktop's colour shows in the gaps between the cards. Smoke puts a black
  scrim of 0.80 under the glass, which the glass frosts in with the desktop,
  for a darker, quieter panel.
- Cards and the clock row are recessed wells: plain dark fills over the
  glass (black 0.25 in Smoke, 0.45 in Glass), no strokes. All text sits on
  a well or on the black band at the top, never on bare glass.
- **Legibility floor.** Over a bright window, the worst case, text must
  keep at least 7:1 (primary), 4.5:1 (secondary) and 3:1 (tertiary) against
  what is under it. For a plain grey well that means no brighter than
  77/255 (sRGB). Worst case measured: the tinted Weather card in Glass over
  a pale desktop, at 7.0, 4.7 and 3.3.
- **Calibration (2026-12-07, real glass, captured by compositing the app's
  windows over the test backdrops, not yet rechecked on a lit display).**
  Dark regular glass levels a
  bright desktop by itself: it settles near 125/255 over pure white and 133
  over a pale desktop. A scrim under it barely matters until about 0.6
  (125, 129, 110, 95, 76, 52 at scrim 0, 0.4, 0.6, 0.7, 0.8, 0.9), and a
  black glass tint makes it lighter, not darker. Wells are linear: glass
  brightness times (1 - opacity). Measured wells: Glass 72 over white and
  75 over pale, Smoke 57 over white and 53 over pale.
  The values live in `PanelMaterial.scrim` and `wellFill` in
  `NotchRootView.swift`; measure with `--calibrate` (below) before changing
  them.
- The top of the panel stays black behind the header and fades out just
  above the cards, so the panel grows out of the notch and the menu bar does
  not show through.
- The Music card is coloured by a dimmed, blurred copy of the cover; the
  play/pause button over it is the one glass control (clear, interactive).
  The Weather card takes a soft radial tint from the sky.
- With Reduce Transparency on, the panel uses Black.
- The shadow lives in a transparent margin round the panel (the window is
  868 by 390 pt, the panel 780 by 334). Clicks in the margin pass through.

Upgrading from the old toggle, style and amount settings maps them once:
off or an amount under 0.2 becomes Black; Clear, or Regular at 0.6 or more,
becomes Glass; Regular between 0.2 and 0.6 becomes Smoke. The old keys are
left in place.

Opening Settings (gear in the panel header, or the menu bar icon) holds the
panel open for a live preview while the Settings window is in front.

## What it shows

| Card | Source | Notes |
|---|---|---|
| Music | Apple Music via AppleScript | Never launches Music. Polls every 5 s collapsed, 1 s open, plus Music's own change notification. Artwork in the collapsed wings while playing. Asks macOS for the Automation permission without prompting until it is granted; if that check gives no answer in 2 s it is dropped for the launch and the script finds out instead. Shows "Waiting for Music" when macOS or Music has not answered for 3 s. Click or drag the progress bar to jump within the track. |
| Agenda | EventKit | Remaining events today and tomorrow (4 shown, today's first), reminders due today or overdue (3 shown). A running event shows the time left; one starting within two hours shows a countdown. Click the circle to complete a reminder. Rechecks every 30 s. |
| Weather | Open-Meteo, no key | Defaults to Bangkok. Change the city in Settings. Refreshes every 30 min. Now, high and low, feels-like, and the next five hours with the chance of rain when any hour reaches 30%. |
| Claude today | `~/.claude/projects/**/*.jsonl` | Local only, nothing sent. Leads with output tokens today; sessions and the grand total (cache reads included, usually most of it) sit in the small print. 7-day bars of output tokens. Responses are deduped by message and request id. Shows this Mac's usage only. No cost estimate. |
| World clock | macOS time zone data | Row under the cards: Bangkok (home), Bangalore, Dublin, Austin. Updates every minute. A weekday label appears when a place's date differs from Bangkok's; moon from 20:00 to 06:59 local. Places are fixed in `ClockZone.defaults` (no Settings UI yet). |

### On the closed notch

While music plays, the notch grows two small wings: cover on the left, a live
waveform on the right. From 15 minutes before a timed event starts (and for 5
minutes after), the right wing shows a countdown instead, with the calendar's
colour on the left when no music is playing. Settings, Agenda turns this off.

## Permissions

The first launch asks for Calendars and Reminders. The first Music refresh
asks to control Music (Automation); if macOS reports the permission as not
decided, the Music card also shows an Allow button. Settings has a row for
each with a shortcut to the right System Settings pane.

`build-app.sh` signs with `NOTCHBOARD_SIGN_IDENTITY` if set, else the first
"Apple Development" identity in the keychain (Xcode, Settings, Accounts, free
personal team), else ad hoc. An ad-hoc signature changes with every build, so
macOS asks for all three permissions again after each rebuild. No identity is
set up on the mini yet, and whether a personal-team identity keeps the grants
across rebuilds is still to be confirmed (rebuild twice, agenda still shows).

## Layout

```
Sources/NotchBoardCore/   pure logic, tested: usage parsing and scanning,
                          Open-Meteo decoding, Music script parsing, notch geometry
Sources/NotchBoard/
  App/                    entry point, AppDelegate (menu bar item), AppModel, Preferences
  Notch/                  NotchController (panel, placement, hover), root and expanded views
  Features/<Name>/        one service plus one card per feature
  Settings/               settings window
  Support/                AppleScript runner
Resources/Info.plist      bundle id local.notchboard, LSUIElement, usage strings
scripts/build-app.sh      release build into build/NotchBoard.app
```

## Debug aids

- `NotchBoard --pinned` starts open and pinned.
- `NotchBoard --snapshot out.png` renders the open panel offscreen after 6 s and quits.
  It never asks for permissions: cards show whatever access the launching
  process already has, which from a shell is usually none.
  Add `--collapsed` for the closed notch. An offscreen render has no real
  glass: add `--backdrop light|dark|busy` to draw a stand-in desktop and fake
  the glass from it. Good for judging tint and contrast, not the material.
- `--demo` fills Music and Agenda with sample data and touches neither Music
  nor EventKit. Add `--sparse` for nearly empty sample data (nothing
  playing, one event tomorrow, no reminders). `--no-prompts` runs a live
  panel that never asks for access. `NotchBoard --pinned --no-prompts --demo`
  is the safe way to look at a dev build on screen.
- `--backdrop-window light|dark|busy|white` (live runs) puts a borderless
  window with a known desktop across the top of the screen, under the panel,
  so real glass can be judged against the same background every time.
  `white` is plain white, the worst case for contrast.
- `--calibrate` replaces the open panel's content with six scrim columns
  (0 to 0.6) under the glass, each holding a ladder of well swatches (0 to
  0.6). One live capture over `--backdrop-window white` gives the brightness
  of every scrim and well combination on real glass. The glass blurs the
  columns into each other, so for a clean number add `--scrim <0...1>` to
  use one scrim across the whole panel. `--scrim` and `--well <0...1>` also
  work without `--calibrate`, to try values on the real panel without a
  rebuild.
- Capturing real glass: a screenshot of the screen works, and so does
  compositing the panel window with the backdrop window through
  ScreenCaptureKit (`SCContentFilter(display:including:)`), which also works
  while the screen is locked. A capture of the panel window alone has no
  backdrop for the glass to sample and comes out near black.
- The dev binary reads its settings from the `NotchBoard` defaults domain,
  for example `defaults write NotchBoard panelMaterial glass`.
- `NOTCHBOARD_DEBUG=1` logs screen, notch and panel geometry, the Music
  permission result and Music script errors to stderr.

## Lessons carried from v1

- Show a clear, short state for every failure. Never surface raw AppleScript errors.
- Browser YouTube control needs JavaScript from Apple Events or Accessibility.
  Out of scope for v2.0 (Apple Music only).

## Not in 2.0

Spotify and browser media, clipboard history, global hotkey, location-based
weather, Claude plan quota (Claude Code passes the 5-hour and 7-day figures to
the statusline script on stdin only; nothing on disk to read yet).

## Icon

`swift scripts/make-icon.swift` redraws `Resources/AppIcon.icns` from code (dark squircle, notch, frosted panel, teal waveform).

## License

MIT. See [LICENSE](LICENSE).
