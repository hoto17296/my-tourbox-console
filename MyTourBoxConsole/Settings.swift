import Foundation

/// User settings, read from a JSON5 file.
struct Settings: Decodable {
    private let keyBindings: [TourBoxInput: Action]

    func action(for event: TourBoxEvent) -> Action? {
        guard !event.isRelease, let input = event.input else { return nil }
        return keyBindings[input]
    }

    private enum CodingKeys: CodingKey { case keyBindings }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var keyBindings: [TourBoxInput: Action] = [:]
        for (name, action) in try container.decode([String: Action?].self, forKey: .keyBindings) {
            guard let input = TourBoxInput(rawValue: name) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .keyBindings, in: container, debugDescription: "Unknown TourBox input \"\(name)\"")
            }
            keyBindings[input] = action
        }
        self.keyBindings = keyBindings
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
          // What each TourBox input does. null means nothing.
          //
          // Actions:
          //   "focusUp", "focusDown", "focusLeft", "focusRight": select another slider
          //   "resetValue": reset the selected slider to its default
          //   { "changeValue": 5 }: move the selected slider by 5 steps (negative: decrease)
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
            "top": null,
            "side": null,

            "c1": null,
            "c2": null,
            "tour": "resetValue",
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
