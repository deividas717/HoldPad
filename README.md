<div align="center">

<img src="docs/icon.png" width="160" alt="HoldPad app icon">

# HoldPad

**Hold ⌘ and the edges of your trackpad become brightness and volume sliders.**<br>
Let go and it is a normal trackpad again.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-3B4256)
![Swift](https://img.shields.io/badge/Swift-AppKit-FF9F0A)
[![MIT license](https://img.shields.io/badge/license-MIT-0A6CFF)](LICENSE)

<img src="docs/pad.png" width="640" alt="The on-screen pad showing brightness at 70% and volume at 45%">

</div>

## How it works

Hold either ⌘ and slide one finger up or down an edge of the trackpad.

| Left edge | Right edge |
| :---: | :---: |
| ☀️ **Brightness** | 🔊 **Volume** |

- **See the level.** A small pad on screen shows the percentage as you slide.
- **Feel the level.** Light haptic ticks follow your finger.
- **Nothing else changes.** ⌘ shortcuts, ⌘-click, multi-finger gestures and the rest of the trackpad keep working.
- **Private.** Free, no account, no network access.

## Install

You need macOS 14 or later. HoldPad runs on Apple silicon and Intel Macs.

1. Download **HoldPad.zip** from the [latest release](https://github.com/deividas717/HoldPad/releases/latest) and open it.
2. Move **HoldPad** to your Applications folder and open it.
3. macOS blocks it the first time, because the app is not notarized by Apple. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.
4. Turn on **HoldPad** under **System Settings > Privacy & Security > Accessibility**.

After an update, macOS may need the Accessibility switch turned off and on again.

### Or build it yourself

```bash
git clone https://github.com/deividas717/HoldPad.git
cd HoldPad
bash build.sh
```

This installs HoldPad in `~/Applications` and opens it, without the first-time block. If Apple's command line tools are missing, the script offers to install them.

## Settings

Click the menu bar icon and choose **Settings…** to:

- pick another hold key: left ⌘, right ⌘, left ⌥, right ⌥, left ⌃ or fn
- turn the on-screen pad or haptic ticks on or off
- open HoldPad at login

<details>
<summary><b>Good to know</b></summary>
<br>

- Touches and brightness use private Apple frameworks, so a macOS update could break them.
- Each slider is a strip along the edge, 12% of the trackpad's width.
- Some external displays and audio outputs don't report their level. HoldPad then leaves the percentage out.
- Settings are in `~/Library/Application Support/HoldPad/config.json`.
- The app icon is drawn by `make-icon.swift`. To change it, edit that file and run `bash make-icon.sh`.

</details>

<details>
<summary><b>Remove HoldPad</b></summary>
<br>

Quit HoldPad, then delete the app from your Applications folder (`~/Applications` if you built it yourself) and `~/Library/Application Support/HoldPad`.

</details>

## License

[MIT](LICENSE)
