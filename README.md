# HoldPad

Hold a key and the two halves of your trackpad become brightness and volume sliders. Let go and it is a normal trackpad again.
Free, no account, no network access. Needs macOS 14 or later.

## Install

    bash build.sh

Then turn on HoldPad under System Settings > Privacy & Security > Accessibility.
After every rebuild, macOS asks for that permission again.

## Use

Hold either ⌘ and slide one finger up or down:

- Left half: brightness.
- Right half: volume.

Change the hold key and other options from the menu bar icon > Settings.
Sideways pointer moves, clicks, multi-finger gestures and ordinary ⌘ shortcuts keep working.

## Good to know

- Touches and brightness use private Apple frameworks, so a macOS update could break them.
- The app icon is drawn by `make-icon.swift`. To change it, edit that file and run `bash make-icon.sh`.
- Settings are in ~/Library/Application Support/HoldPad/config.json.

## Remove

Quit HoldPad, then delete ~/Applications/HoldPad.app and the settings folder above.

## License

MIT, see [LICENSE](LICENSE).
