<div align="center">

<img src="docs/icon.png" width="160" alt="HoldPad app icon">

# HoldPad

**Hold ⌘ and your trackpad becomes two big sliders: brightness and volume.**<br>
Let go and it is a normal trackpad again.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-3B4256)
![Swift](https://img.shields.io/badge/Swift-AppKit-FF9F0A)
[![MIT license](https://img.shields.io/badge/license-MIT-0A6CFF)](LICENSE)

<img src="docs/pad.png" width="640" alt="The on-screen pad showing brightness at 70% and volume at 45%">

</div>

## How it works

Hold either ⌘ and slide one finger up or down.

| Left half of the trackpad | Right half of the trackpad |
| :---: | :---: |
| ☀️ **Brightness** | 🔊 **Volume** |

- **See the level.** A small pad on screen shows the percentage as you slide.
- **Feel the level.** Light haptic ticks follow your finger.
- **Nothing else changes.** ⌘ shortcuts, ⌘-click, sideways pointer moves and multi-finger gestures keep working.
- **Private.** Free, no account, no network access.

## Install

You need macOS 14 or later. HoldPad is built on your own Mac:

```bash
git clone https://github.com/deividas717/HoldPad.git
cd HoldPad
bash build.sh
```

This installs HoldPad in `~/Applications` and opens it. If Apple's command line tools are missing, the script offers to install them.

Then turn on **HoldPad** under **System Settings > Privacy & Security > Accessibility**. macOS asks for this again after every rebuild.

## Settings

Click the menu bar icon and choose **Settings…** to:

- pick another hold key: left ⌘, right ⌘, left ⌥, right ⌥, left ⌃ or fn
- turn the on-screen pad or haptic ticks on or off
- open HoldPad at login

<details>
<summary><b>Good to know</b></summary>
<br>

- Touches and brightness use private Apple frameworks, so a macOS update could break them.
- While you hold ⌘, moving one finger straight up or down always moves a slider. To move the pointer, start sideways.
- Some external displays and audio outputs don't report their level. HoldPad then leaves the percentage out.
- Settings are in `~/Library/Application Support/HoldPad/config.json`.
- The app icon is drawn by `make-icon.swift`. To change it, edit that file and run `bash make-icon.sh`.

</details>

<details>
<summary><b>Remove HoldPad</b></summary>
<br>

Quit HoldPad, then delete `~/Applications/HoldPad.app` and `~/Library/Application Support/HoldPad`.

</details>

## License

[MIT](LICENSE)
