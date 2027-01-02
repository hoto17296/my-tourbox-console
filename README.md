# My TourBox Console
A macOS app for controlling Adobe Lightroom (not Classic) with TourBox Elite.

![](image.png)

## Installation

Requires macOS 27 or later on a Mac with Apple silicon.

1. Connect TourBox Elite to your Mac in System Settings > Bluetooth.
2. Download the zip file from [Releases](https://github.com/hoto17296/my-tourbox-console/releases), open it, and move the app to the Applications folder.
3. Open the app. macOS blocks it the first time because it is not notarized by Apple. Go to System Settings > Privacy & Security, and click "Open Anyway".
4. Allow Bluetooth access when asked. macOS may ask again after you update the app.

## Sidebar

The sidebar shows the connections to TourBox Elite and Lightroom. The button in the title bar (control-command-S) shrinks it to icons. Click an icon to expand it again.

## Modes

- **Edit mode**: a single photo is open in Lightroom, and TourBox moves the sliders.
- **Grid mode**: Lightroom shows several photos, and TourBox selects one of them.

By default, the button on the left side of TourBox (`side`) switches between the modes. `c1` always goes to grid mode and `c2` always goes to edit mode. In grid mode, the left / right buttons and the knob select the previous / next photo, and the scroll wheel moves up / down. In both modes, the dial selects the previous / next photo, and `top` sets or removes the reject flag.

Moving up / down sends arrow keys to Lightroom, so macOS asks you to allow the app in System Settings > Privacy & Security > Accessibility. If it stops working after you update the app, remove the app from that list and allow it again. Everything else works without this permission.

The app also follows when you switch the view in Lightroom, after about a second.

## Settings

The TourBox key bindings can be changed in `$XDG_CONFIG_HOME/my-tourbox-console/settings.json`, or `~/.config/my-tourbox-console/settings.json` if the variable is not set. The app creates the file with the defaults on launch if it does not exist.

- The format is JSON5, so comments and trailing commas are allowed.
- Restart the app to apply changes.
- Apps opened from Finder or the Dock do not see variables set in your shell's startup files.

`keyBindings` maps each TourBox input to an action in edit mode, and `gridKeyBindings` does the same in grid mode:

```json5
{
  "keyBindings": {
    "up": "focusUp",
    "knobCw": { "changeValue": 1 },
    "dialCw": "nextPhoto",
    "side": "toggleMode",
    "c1": null,
  },
  "gridKeyBindings": {
    "knobCw": "nextPhoto",
    "side": "toggleMode",
  },
}
```

Without `gridKeyBindings`, the defaults are used for grid mode. Files created by version 0.1 set `side`, `c1` and `c2` to `null` in `keyBindings`. To switch modes from edit mode, change them to `"toggleMode"`, `"showGrid"` and `"showEdit"`.

| Action | Effect |
|---|---|
| `"focusUp"`, `"focusDown"` | Select the previous / next slider |
| `"focusLeft"`, `"focusRight"` | Select the slider in the column to the left / right |
| `"resetValue"` | Reset the selected slider to its default (Temp has no default, so it does not change) |
| `{ "changeValue": 5 }` | Move the selected slider by this many steps. Use a negative integer to decrease |
| `"toggleMode"` | Switch between edit mode and grid mode |
| `"showGrid"`, `"showEdit"` | Switch to grid mode / edit mode |
| `"nextPhoto"`, `"previousPhoto"` | Select the next / previous photo |
| `"photoUp"`, `"photoDown"` | Select the photo above / below (grid mode only). This brings Lightroom to the front |
| `"toggleReject"` | Set or remove the reject flag of the photo |
| `null` | Do nothing. Inputs that are not listed also do nothing |

One step is 0.05 for Exposure, 50 K for Temp (less below 2,000 K, more above 7,900 K), 0.1 for Straighten, and 1 for the others.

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
