<p align="center">
  <a href="https://macloving.app/apps/colorstill"><img src="docs/icon.png" width="128" height="128" alt="ColorStill app icon"></a>
</p>

<h1 align="center">ColorStill for Mac</h1>

<p align="center"><strong>Pick, tune and keep colors from anywhere on your screen.</strong></p>

<p align="center">
  <img alt="macOS: 15+" src="https://img.shields.io/badge/macOS-15%2B-1f6feb">
  <img alt="Mac: Apple silicon" src="https://img.shields.io/badge/Mac-Apple%20silicon-444">
  <img alt="License: GPL-3.0" src="https://img.shields.io/badge/License-GPL--3.0-2ea043">
  <img alt="Price: Free" src="https://img.shields.io/badge/Price-Free-8957e5">
</p>

<p align="center">
  <a href="https://macloving.app/download/colorstill"><strong>Download</strong></a> ·
  <a href="https://macloving.app/apps/colorstill">Website</a> ·
  <a href="#features">Features</a> ·
  <a href="#questions">Questions</a> ·
  <a href="https://macloving.app/support">Support</a>
</p>

Grab the exact color of anything on your screen and copy it in the format your work needs.

<!-- screenshot: docs/screenshot-light.png and docs/screenshot-dark.png go here once they exist -->

## What it does

ColorStill is a Mac color picker for designers and developers who keep needing exact color values. It sits in a window or the menu bar until you need a color, with no account to set up.

Use it to:

- Match a color you spotted in any app
- Drop color values straight into CSS or Swift code
- Confirm that text stays readable on its background
- Build up a set of colors for a project

## Features

- **Pick from anywhere:** Sample any pixel on screen with the macOS magnifier loupe.
- **Ten formats:** HEX, RGB, HSL, HSB, CSS rgb(), hsl(), oklch() and Display P3, SwiftUI and AppKit, each a click to copy.
- **Precise adjustment:** RGB, HSB and HSL sliders with alpha, plus a HEX field you can type into.
- **Contrast check:** See the WCAG ratio with AA and AAA results for normal and large text.
- **History and palettes:** Recent colors are kept for you, and you can star favorites and drag colors into palettes.
- **Paste a color:** Paste a HEX code, an rgb() or hsl() value, or a CSS color name to load it.
- **Menu bar:** Pick a color or copy a recent one from the menu bar.
- **Color names:** Each color gets a plain description, like Muted Teal, and its nearest CSS name.

## Install

1. [Download ColorStill](https://macloving.app/download/colorstill) from macloving.app.
2. Open the disk image and drag ColorStill to Applications.
3. Open it. ColorStill checks macloving.app for updates and installs them when you agree.

The download is signed and notarized by Apple. It's free, with no Macloving account.

## Requirements

- macOS 15 or later
- A Mac with Apple silicon

## Privacy

- **Network:** Only checks macloving.app for updates.
- **Your data:** Your history, favorites and palettes are stored in one file on your Mac.

Read the full [privacy policy](https://macloving.app/privacy).

## Questions

### Does it need Screen Recording permission?

No. It uses the color sampler built into macOS, which doesn't ask for it.

### Why does my HEX value look off for a very vivid color?

HEX, RGB and HSL can only describe sRGB, so ColorStill shows the nearest match and tells you. Display P3, OKLCH and the code values stay exact.

### How many colors does History keep?

100 by default, and you can set it from 25 to 500. A color already in the list moves to the top instead of repeating.

## Build from source

You need Xcode 27 or later.

```bash
git clone https://github.com/maclovingapp-org/ColorStill.git
cd ColorStill
open ColorStill.xcodeproj
```

Pick the **ColorStill** scheme, choose your own team under Signing & Capabilities, and press Run.

[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how the code is laid out and tested.

## Help and contributing

- Found a bug or have an idea? [Open an issue](https://github.com/maclovingapp-org/ColorStill/issues).
- Want to send a change? Read [CONTRIBUTING.md](CONTRIBUTING.md) first.
- Found a security problem? Please report it privately. [SECURITY.md](SECURITY.md) explains how.

## More free Mac apps from Macloving

- [Fontwell](https://github.com/maclovingapp-org/Fontwell): Every font, ready when needed.
- [IconSpace](https://macloving.app/apps/iconspace): Design app icons as editable layers with lit materials, then export everything Xcode needs.
- [Lumera](https://github.com/maclovingapp-org/Lumera): A layered image editor for photos, painting and design, with every edit kept changeable.
- [Prismatica](https://github.com/maclovingapp-org/Prismatica): A color-palette studio for your Mac.

See [all apps](https://macloving.app/apps).

## License

ColorStill is released under the [GPL-3.0 license](LICENSE). Third-party parts keep their own licenses.

The Macloving and ColorStill names, logos and icons are not covered by that license. Please use your own if you publish a changed version.

© 2026 Macloving, a Space Cherries LLC product.
