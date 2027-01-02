# My TourBox Console
A macOS app for controlling Adobe Lightroom (not Classic) with TourBox Elite.

![](image.png)

## Installation

Requires macOS 27 or later on a Mac with Apple silicon.

1. Connect TourBox Elite to your Mac in System Settings > Bluetooth.
2. Download the zip file from [Releases](https://github.com/hoto17296/my-tourbox-console/releases), open it, and move the app to the Applications folder.
3. Open the app. macOS blocks it the first time because it is not notarized by Apple. Go to System Settings > Privacy & Security, and click "Open Anyway".
4. Allow Bluetooth access when asked. macOS may ask again after you update the app.
5. In Lightroom, turn on "Enable external controllers" under Preferences > Interface.
6. Click "Connect" under Lightroom in the sidebar of the app, then click "Pair" in Lightroom.

## Sidebar

The sidebar shows the connections to TourBox Elite and Lightroom. The button in the title bar (control-command-S) shrinks it to icons. Click an icon to expand it again.

"Show Bindings" under TourBox Elite opens a window with a picture of the device. Move the pointer over a button to see what it does in each mode.

## Modes

- **Edit mode**: a single photo is open in Lightroom, and TourBox moves the sliders.
- **Grid mode**: Lightroom shows several photos, and TourBox selects one of them.

The default key bindings are:

| TourBox | Edit mode | Grid mode |
|---|---|---|
| D-pad up / down | Select another slider | - |
| D-pad left / right | Select a slider in another column | Previous / next photo |
| Scroll | Select another slider | Photo above / below |
| Knob | Change the value | Previous / next photo |
| Dial | Previous / next photo | Previous / next photo |
| Side | Go to grid mode | Go to edit mode |
| C1 / C2 | Go to grid mode / edit mode | Go to grid mode / edit mode |
| Top | Set or remove the reject flag | Set or remove the reject flag |
| Tour | Reset the value | - |
| Tall | Show or hide the filmstrip | - |
| Short | Show or hide the original photo | - |

Moving up / down in the grid, the filmstrip and the original photo are not part of the Lightroom API. The app uses arrow keys and the menu of Lightroom for them, so macOS asks you to allow the app in System Settings > Privacy & Security > Accessibility. If it stops working after you update the app, remove the app from that list and allow it again. Everything else works without this permission.

The app also follows when you switch the view in Lightroom, after about a second.

## Settings

The TourBox key bindings can be changed in `$XDG_CONFIG_HOME/my-tourbox-console/settings.json`, or `~/.config/my-tourbox-console/settings.json` if the variable is not set. The app creates the file with the defaults on launch if it does not exist.

- The format is JSON5, so comments and trailing commas are allowed.
- Restart the app to apply changes.
- Apps opened from Finder or the Dock do not see variables set in your shell's startup files.

`bindings` maps each TourBox input to an action:

```json5
{
  "bindings": {
    // In every mode
    "default": {
      "dial.right": "photo.next",
      "side.click": "mode.toggle",
      "top.click": "flag.toggleReject",
    },
    // Only in edit mode
    "edit": {
      "knob.right": { "value.change": 1 },
      "top.click": null,
    },
    // Only in grid mode
    "grid": {
      "knob.right": "photo.next",
    },
  },
}
```

- `edit` and `grid` take precedence over `default`. In this example, `top.click` does nothing in edit mode.
- Each of the three blocks can be left out. Inputs that are not listed do nothing.
- If the file has a mistake, the app shows an error and uses the default key bindings.

`haptics` sets how strongly TourBox vibrates when a control is turned:

```json5
{
  "bindings": { /* ... */ },
  "haptics": {
    "default": { "knob": "weak", "scroll": "off", "dial": "strong" },
    "grid": { "knob": "off" },
  },
}
```

- The controls are `knob`, `scroll` and `dial`. The strengths are `"off"`, `"weak"` and `"strong"`.
- `edit` and `grid` take precedence over `default`, as in `bindings`. Everything that is not listed is off.

Version 0.2 and older used a different format (`keyBindings`) and other names, which are no longer read. To start again with the defaults, delete the file and restart the app.

| Input | Names |
|---|---|
| Scroll | `scroll.up`, `scroll.down`, `scroll.click` |
| Knob | `knob.right`, `knob.left`, `knob.click` |
| Dial | `dial.right`, `dial.left`, `dial.click` |
| D-pad | `up.click`, `down.click`, `left.click`, `right.click` |
| Buttons | `tall.click`, `short.click`, `top.click`, `side.click`, `c1.click`, `c2.click`, `tour.click` |

To find the name of an input, open Window > TourBox Input Monitor and press it.

| Action | Effect |
|---|---|
| `"focus.up"`, `"focus.down"` | Select the previous / next slider |
| `"focus.left"`, `"focus.right"` | Select the slider in the column to the left / right |
| `"value.reset"` | Reset the selected slider to its default (Temp has no default, so it does not change) |
| `{ "value.change": 5 }` | Move the selected slider by this many steps. Use a negative integer to decrease |
| `"mode.toggle"` | Switch between edit mode and grid mode |
| `"mode.edit"`, `"mode.grid"` | Switch to edit mode / grid mode |
| `"photo.prev"`, `"photo.next"` | Select the previous / next photo |
| `"photo.up"`, `"photo.down"` | Select the photo above / below (grid mode only). This brings Lightroom to the front |
| `"flag.toggleReject"` | Set or remove the reject flag of the photo |
| `"view.toggleFilmstrip"` | Show or hide the filmstrip (edit mode only) |
| `"view.toggleOriginal"` | Show or hide the original photo (edit mode only) |
| `null` | Do nothing |

One step is 0.05 for Exposure, 50 K for Temp (less below 2,000 K, more above 7,900 K), 0.1 for Straighten, and 1 for the others.

## Development

Open `MyTourBoxConsole.xcodeproj` in Xcode, or use the command line:

```sh
# Run the tests
xcodebuild -scheme MyTourBoxConsole -derivedDataPath build test

# Build "build/Build/Products/Release/My TourBox Console.app"
xcodebuild -scheme MyTourBoxConsole -derivedDataPath build -configuration Release build
```

If the app says it is connected but gets no input from TourBox, look for a second "My TourBox Console" process in Activity Monitor. Xcode previews leave one running, and macOS then passes no TourBox data to the app. Quit that process and restart the app.

The app is in Japanese or English, following the language settings of macOS. The translations are in `MyTourBoxConsole/Localizable.xcstrings`.

### Release

Push a version tag. GitHub Actions then runs the tests, builds the app with that version, and publishes it on Releases.

```sh
git tag v0.1.0
git push origin v0.1.0
```
