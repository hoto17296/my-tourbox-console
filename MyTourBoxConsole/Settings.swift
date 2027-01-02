import Foundation

/// User settings, read from a JSON5 file.
struct Settings: Decodable {
    private let keyBindings: [TourBoxInput: Action]
    private let gridKeyBindings: [TourBoxInput: Action]

    func action(for event: TourBoxEvent, in mode: Lightroom.Mode) -> Action? {
        guard !event.isRelease, let input = event.input else { return nil }
        return (mode == .grid ? gridKeyBindings : keyBindings)[input]
    }

    private enum CodingKeys: CodingKey { case keyBindings, gridKeyBindings }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        keyBindings = try Self.bindings(in: container, forKey: .keyBindings)
        // Files created by older versions do not have this key.
        gridKeyBindings = container.contains(.gridKeyBindings)
            ? try Self.bindings(in: container, forKey: .gridKeyBindings)
            : Self.default.gridKeyBindings
    }

    private static func bindings(
        in container: KeyedDecodingContainer<CodingKeys>, forKey key: CodingKeys
    ) throws -> [TourBoxInput: Action] {
        var bindings: [TourBoxInput: Action] = [:]
        for (name, action) in try container.decode([String: Action?].self, forKey: key) {
            guard let input = TourBoxInput(rawValue: name) else {
                throw DecodingError.dataCorruptedError(
                    forKey: key, in: container, debugDescription: "Unknown TourBox input \"\(name)\"")
            }
            bindings[input] = action
        }
        return bindings
    }

    init(json5 data: Data) throws {
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        self = try decoder.decode(Settings.self, from: data)
    }

    // MARK: File

    /// `$XDG_CONFIG_HOME/my-tourbox-console/settings.json`, or under `~/.config` if the variable is not set.
    static func fileURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        // The XDG specification says to ignore relative paths.
        let config = environment["XDG_CONFIG_HOME"].flatMap { $0.hasPrefix("/") ? URL(filePath: $0) : nil }
            ?? URL.homeDirectory.appending(path: ".config")
        return config.appending(path: "my-tourbox-console/settings.json")
    }

    /// Reads the file, creating it with the defaults if it does not exist.
    static func load(from url: URL) throws -> Settings {
        do {
            return try Settings(json5: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(defaultFile.utf8).write(to: url, options: .withoutOverwriting)
            return .default
        }
    }

    // MARK: Defaults

    static let `default` = try! Settings(json5: Data(defaultFile.utf8))

    static let defaultFile = """
        // Settings for My TourBox Console.
        // The format is JSON5, so comments and trailing commas are allowed.
        // Restart the app to apply changes.
        {
          // What each TourBox input does in edit mode. null means nothing.
          //
          // Actions:
          //   "focusUp", "focusDown", "focusLeft", "focusRight": select another slider
          //   "resetValue": reset the selected slider to its default
          //   { "changeValue": 5 }: move the selected slider by 5 steps (negative: decrease)
          //   "toggleMode": switch between edit mode and grid mode
          //   "showGrid", "showEdit": switch to grid mode / edit mode
          //   "nextPhoto", "previousPhoto": select another photo (grid mode only)
          //   "photoUp", "photoDown": select the photo above / below (grid mode only)
          //   "toggleReject": set or remove the reject flag of the photo
          //
          // The "TourBox Input Monitor" window shows the name of each input.
          "keyBindings": {
            "up": "focusUp",
            "down": "focusDown",
            "left": "focusLeft",
            "right": "focusRight",

            "scrollUp": "focusUp",
            "scrollDown": "focusDown",
            "scrollPress": null,

            "knobCw": { "changeValue": 1 },
            "knobCcw": { "changeValue": -1 },
            "knobPress": null,

            "dialCw": { "changeValue": 5 },
            "dialCcw": { "changeValue": -5 },
            "dialPress": null,

            "tall": null,
            "short": null,
            "top": "toggleReject",
            "side": "toggleMode",

            "c1": "showGrid",
            "c2": "showEdit",
            "tour": "resetValue",
          },

          // The same for grid mode, where a photo is selected.
          "gridKeyBindings": {
            "up": null,
            "down": null,
            "left": "previousPhoto",
            "right": "nextPhoto",

            "scrollUp": "photoUp",
            "scrollDown": "photoDown",
            "scrollPress": null,

            "knobCw": "nextPhoto",
            "knobCcw": "previousPhoto",
            "knobPress": null,

            "dialCw": "nextPhoto",
            "dialCcw": "previousPhoto",
            "dialPress": null,

            "tall": null,
            "short": null,
            "top": "toggleReject",
            "side": "toggleMode",

            "c1": "showGrid",
            "c2": "showEdit",
            "tour": null,
          },
        }

        """
}

extension DecodingError {
    /// Says what is wrong and where, unlike `localizedDescription`.
    var detail: String {
        let context = switch self {
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .keyNotFound(_, let context),
             .dataCorrupted(let context): context
        @unknown default: DecodingError.Context(codingPath: [], debugDescription: localizedDescription)
        }
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        let cause = (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
        return [path, cause ?? context.debugDescription].filter { !$0.isEmpty }.joined(separator: ": ")
    }
}
