# HoldPad

Hold a key and your trackpad becomes a control pad. Let go and it is a normal trackpad again.
Free, no account, no network access. Needs macOS 14 or later.

## Install

    bash build.sh

Then turn on HoldPad under System Settings > Privacy & Security > Accessibility.
After every rebuild, macOS asks for that permission again.

## Use

Hold either ⌘ and use one finger:

- Left edge: brightness. Right edge: volume.
- Top strip: previous, play/pause, next. The button fires when you lift your finger.
- Middle: draw a circle (Mission Control), a tick (screenshot area) or a Z (undo).

Change everything, add layouts for single apps and teach new shapes from the menu bar icon > Settings.
Two-finger gestures and ordinary ⌘ shortcuts keep working.

## Good to know

- Touches and brightness use private Apple frameworks, so a macOS update could break them.
- Built-in shortcuts and "Press keys" use US key positions.
- Settings are in ~/Library/Application Support/HoldPad/config.json.

## Remove

Quit HoldPad, then delete ~/Applications/HoldPad.app and the settings folder above.
