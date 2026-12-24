# Changelog

All notable changes to ColorStill. Versions follow [Semantic Versioning](https://semver.org): **major** for breaking or data-format changes, **minor** for new features, **patch** for fixes and polish. The build number (`CFBundleVersion`) is set automatically from the Git commit count.

## [1.4.4] - 2026-12-24

- Pasting a huge amount of text no longer freezes ColorStill.
- An edit made just before you quit is saved.
- The About window has a new look.

## [1.4.3] - 2026-11-04

- Now built for Apple silicon Macs.

## [1.4.2] - 2026-11-02

- New app icon from the final Macloving design.
- Refreshed menu bar droplet to match the new icon.

## [1.4.1] - 2026-11-02

- New About window with links to the Macloving website, support and privacy policy.
- Settings shows just the version number.

## [1.4.0] - 2026-11-01

- ColorStill is now available from Macloving (macloving.app), signed with Developer ID and notarized by Apple.
- Automatic updates: ColorStill checks for new versions itself. "Check for Updates…" and "Get Beta Updates" are in the ColorStill menu, and "Report a Problem…" is in the Help menu.
- New bundle identifier, `com.macloving.colorstill`. Preferences and saved colors from earlier builds (`com.local.ColorStill`) are not carried over; the copy-over from the old "Color Picker" name is gone too.

## [1.3.2] - 2026-10-12

- The menu bar droplet now points to the bottom-left, matching the app icon.

## [1.3.1] - 2026-10-12

- App icon now uses the provided purple droplet artwork as-is, packaged as an Icon Composer icon so macOS shows it full size instead of shrinking it into a gray frame.
- Removed the icon generator script, which is no longer needed.

## [1.3.0] - 2026-10-12

- New app icon: a single glossy droplet, pink to purple to blue, with its point reaching toward the top-left, on a light porcelain tile with the Liquid Glass treatment (macOS draws the dark and tinted versions).
- The menu bar icon is now the same droplet shape, drawn as a monochrome template so it matches light and dark menu bars. The droplet geometry is shared by the icon script and the app (`DropletShape`).

## [1.2.5] - 2026-10-12

- Narrowed the recent-colors fade to 40 pt (from 64): the last chip still dissolves softly, and the one before it stays fully visible.

## [1.2.4] - 2026-10-12

- Wider, softer fade on the recent-colors strip: the fade now spans about two chips and eases out gradually instead of in a straight line.

## [1.2.3] - 2026-10-12

- The recent-colors strip now fades out at its edges instead of cutting the last chip off sharply. The fade appears only on a side that has more colors to scroll to, so the left edge stays crisp until you scroll.

## [1.2.2] - 2026-10-07

- Much lighter slider dragging: CPU during a continuous drag dropped from ~98% to ~45% (18 → 7.5 ms per update), and the main thread now has spare time instead of being saturated. Measured with `script/benchmark.sh` on a large library.
- Picks are cheaper (~165 → ~75 ms of CPU each) and memory after heavy use fell from ~190 MB to ~66 MB.
- Removed the rolling-digit text animation on the HEX value and contrast ratio, which forced the color specimen to be redrawn on the CPU every animation frame.
- Slider and typed edits update instantly instead of starting a new crossfade on every change; picks, pastes and restores still crossfade.
- The menu bar item, main menus, toolbar color icon and window tint follow the settled color (updated when an edit finishes) instead of re-rendering on every slider tick.
- The library is saved on a background queue; quitting still writes synchronously, so nothing is lost or written out of order.
- Menu swatch images are cached; removed dead layout code.
- Fixed: focusing a slider's number field and leaving it without typing rounded the color to the displayed whole number, subtly changing it.
- Builds install to /Applications and launch from there.
- Added `script/benchmark.sh`, a reproducible performance harness (compiled only into benchmark builds).

## [1.2.1] - 2026-10-07

- Builds are signed with your Apple Development certificate (hardened runtime) instead of ad-hoc, so every rebuild keeps the same identity and macOS stops re-asking for permissions you've already granted.
- The build script picks the first Apple Development certificate automatically, accepts `SIGN_IDENTITY` to choose another, and falls back to ad-hoc with a warning if none is installed.

## [1.2.0] - 2026-09-24

- The title bar is gone: the window's Liquid Glass now runs edge to edge, and the toolbar controls float on it as two glass capsules (navigation on the left, Pick Color and the inspector toggle on the right).
- VoiceOver labels for the Pick Color and inspector buttons.

## [1.1.0] - 2026-09-23

- Renamed the app to ColorStill (bundle ID `com.local.ColorStill`). Your preferences and saved colors are copied over from Color Picker on first launch.
- New, lighter app icon: a single drop of color held still above two quiet ripples, rendered as Liquid Glass.
- Automatic versioning: `VERSION` plus this changelog, a build number taken from the Git commit count, and the version shown in Settings → General.

## [1.0.0] - 2026-09-23

First version, developed as "Color Picker".

- Native screen sampling with `NSColorSampler`, auto-copy of the default format and a confirmation sound.
- Ten formats (HEX, RGB, HSL, HSB, CSS rgb/hsl/oklch/display-p3, SwiftUI, AppKit), exact Display P3 handling.
- RGB/HSB/HSL editing with needle sliders, HEX entry with inline validation.
- History, favorites and palettes with drag and drop, persisted locally.
- WCAG contrast checker, color-space details, menu bar item, Settings.
- Fixed 520×640 window with toolbar navigation, a Liquid Glass body and an inspector that widens the window.
