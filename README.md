# My TourBox Console
A macOS app for controlling Adobe Lightroom (not Classic) with TourBox Elite.

![](image.png)

## Controls

| Action | TourBox | Keyboard / mouse |
|---|---|---|
| Select a slider | Up / Down / Left / Right, Scroll | Arrow keys, hover |
| Change the value | Knob (fine), Dial (5x) | `+` / `-`, wheel, drag |
| Reset the value | Tour | `Esc`, double-click |

The TourBox assignments are in `MyTourBoxConsole/TourBoxMapping.swift`.

## Development

Open `MyTourBoxConsole.xcodeproj` in Xcode, or use the command line:

```sh
# Run the tests
xcodebuild -scheme MyTourBoxConsole -derivedDataPath build test

# Build "build/Build/Products/Release/My TourBox Console.app"
xcodebuild -scheme MyTourBoxConsole -derivedDataPath build -configuration Release build
```

The app is in Japanese or English, following the language settings of macOS. The translations are in `MyTourBoxConsole/Localizable.xcstrings`.
