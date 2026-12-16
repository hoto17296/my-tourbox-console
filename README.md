# My TourBox Console
A macOS app for controlling Adobe Lightroom (not Classic) with TourBox Elite.

![](image.png)

## Installation

Requires macOS 27 or later on a Mac with Apple silicon.

1. Connect TourBox Elite to your Mac in System Settings > Bluetooth.
2. Download the zip file from [Releases](https://github.com/hoto17296/my-tourbox-console/releases), open it, and move the app to the Applications folder.
3. Open the app. macOS blocks it the first time because it is not notarized by Apple. Go to System Settings > Privacy & Security, and click "Open Anyway".
4. Allow Bluetooth access when asked. macOS may ask again after you update the app.

## Settings

The TourBox key bindings can be changed in `$XDG_CONFIG_HOME/my-tourbox-console/settings.json`, or `~/.config/my-tourbox-console/settings.json` if the variable is not set. The app creates the file with the defaults on launch if it does not exist.

- The format is JSON5, so comments and trailing commas are allowed.
- Restart the app to apply changes.
- Apps opened from Finder or the Dock do not see variables set in your shell's startup files.

`keyBindings` maps each TourBox input to an action:

```json5
{
  "keyBindings": {
    "up": "focusUp",
    "dialCw": { "changeValue": 5 },
    "c1": null,
  },
}
```

| Action | Effect |
|---|---|
| `"focusUp"`, `"focusDown"` | Select the previous / next slider |
| `"focusLeft"`, `"focusRight"` | Select the slider in the column to the left / right |
| `"resetValue"` | Reset the selected slider to its default (Temp has no default, so it does not change) |
| `{ "changeValue": 5 }` | Move the selected slider by this many steps. Use a negative integer to decrease |
| `null` | Do nothing. Inputs that are not listed also do nothing |

One step is 0.05 for Exposure, 50 K for Temp (more above 7,000 K), 0.1 for Straighten, and 1 for the others.

The file created by the app lists all the inputs. To find the name of an input, open Window > TourBox Input Monitor and press it.

## Development

Open `MyTourBoxConsole.xcodeproj` in Xcode, or use the command line:

```sh
# Run the tests
xcodebuild -scheme MyTourBoxConsole -derivedDataPath build test

# Build "build/Build/Products/Release/My TourBox Console.app"
xcodebuild -scheme MyTourBoxConsole -derivedDataPath build -configuration Release build
```

The app is in Japanese or English, following the language settings of macOS. The translations are in `MyTourBoxConsole/Localizable.xcstrings`.

### Release

Push a version tag. GitHub Actions then runs the tests, builds the app with that version, and publishes it on Releases.

```sh
git tag v0.1.0
git push origin v0.1.0
```
