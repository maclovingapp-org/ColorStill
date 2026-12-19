# Working on ColorStill

## Run

```bash
./script/build_and_run.sh           # build (release), sign, install to /Applications, launch
./script/build_and_run.sh --verify  # same, then confirm the process is running
./script/build_and_run.sh --no-launch    # build and install only
./script/build_and_run.sh --no-install   # run from build/ instead of /Applications
CONFIG=debug ./script/build_and_run.sh
```

The script quits a running copy, builds with SwiftPM, stages a real `.app` bundle (Info.plist, compiled icon), signs it with your Apple Development certificate (set `SIGN_IDENTITY` to pick another; ad-hoc if none is installed) and opens it with `open`. A stable signature means macOS remembers permissions across rebuilds.

## Benchmark

```bash
./script/benchmark.sh 3
```

Builds a separate binary with `-DBENCHMARK` (normal builds contain none of this code) and runs it against a large temporary library — 500 recents, 200 favorites, 30 palettes of 40 colors — never your real one. Each run reports launch-to-window time, CPU during a 10-second simulated slider drag and during a burst of picks, idle CPU, library save/load time, memory footprint, a check that the saved library matches memory, and WindowServer CPU. A window appears for about 25 seconds per run.

## Test

```bash
swift test
```

The tests cover HEX/RGB/HSL/HSB/OKLCH/Display P3 conversion and round trips, parsing and rejection of invalid input, alpha handling, CSS and code formatting, locale-independent number output, WCAG contrast ratios against WebAIM reference values, AA/AAA classification, history deduplication and coalescing, palette ordering, and library encoding, decoding and corrupt-file recovery.

## Layout

```
Sources/ColorStillCore/   Platform-independent logic (tested)
  Models/                  ColorValue, HSL/HSB/OKLCH, formats, edit state, library types
  Services/                Formatter, parser, contrast, naming, history rules, persistence
  Support/                 Color math, locale-safe numbers, CSS named colors
Sources/ColorStill/       The app
  App/                     App entry point, delegate, menu commands
  Stores/                  AppModel (current color, clipboard, sampling), LibraryStore, preferences
  Services/                Screen sampling, pasteboard, system color panel, windows and alerts
  Support/                 AppKit/SwiftUI bridging, drag and drop
  Views/                   Main window, workspace, collections, inspector, settings, menu bar
Tests/ColorStillCoreTests/
Resources/                 Info.plist and AppIcon.icon (the app icon artwork)
script/                    build_and_run.sh, bump_version.sh, benchmark.sh
VERSION, CHANGELOG.md       Marketing version and release notes
```

## Behavior notes

- **Sampling** uses `NSColorSampler`, which does not need Screen Recording permission. Samples are converted from the display's color space into extended sRGB, so wide-gamut colors keep their exact Display P3 values.
- **Wide gamut.** HEX, RGB, HSL and HSB describe the nearest sRGB color and say so. CSS `color(display-p3 …)`, `oklch()` and the SwiftUI/AppKit initializers stay exact.
- **History** keeps up to 100 colors by default (25–500 in Settings). A color that's already in the list moves to the top instead of repeating. Slider and field adjustments are saved once the value settles, and edits within 20 seconds of each other refine a single entry.
- **Library file.** `~/Library/Application Support/com.macloving.colorstill/Library.json` holds history, favorites, palettes and the current color, written atomically. If the file can't be read, it's kept alongside as `Library.unreadable-<timestamp>.json` and the app starts with an empty library.
- **⌘C / ⌘V** copy and paste colors in the main window. Inside a text field they work on text as usual.
- **Workspace.** Navigation lives in the toolbar: a segmented control for Current Color, Recents and Favorites, and a Palettes menu that shows each palette's colors (rename or delete a palette from its own view). The window is Liquid Glass from edge to edge, with no separate title bar; the toolbar controls float on it as two glass capsules (`NSGlassEffectView`, faintly tinted by the selected color; behind-window vibrancy before macOS 26). The window is a fixed 520×640pt; the inspector (toolbar button or ⌃⌘I) widens it by 300pt and it shrinks back when the inspector closes.
- **Auto-copy.** After a pick, the default format (HEX unless changed) is copied automatically. Turn it off or on from the menu bar item, the app menu, the Color menu or Settings.
- **Pick sound.** A short system "Pop" confirms each successful pick (not a cancelled one). It has its own toggle in the same places.

## Keyboard shortcuts

| Action | Shortcut |
| --- | --- |
| Pick Color | ⇧⌘P |
| Copy current / selected color (default format) | ⌘C or ⇧⌘C |
| Copy As HEX … AppKit | ⌥⌘1 … ⌥⌘0 |
| Paste a color | ⌘V |
| Add to / Remove from Favorites | ⌘D |
| Show Colors panel | ⌥⌘C |
| New Palette | ⇧⌘N |
| Current Color / Recents / Favorites | ⌘1 / ⌘2 / ⌘3 |
| Show or hide Inspector | ⌃⌘I |
| Settings | ⌘, |
