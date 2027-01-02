import Foundation

/// User settings, read from a JSON5 file.
struct Settings: Decodable {
    /// "default" applies in every mode. The entries of a mode take precedence, including null.
    private enum Section: String {
        case `default`, edit, grid

        init(_ mode: Lightroom.Mode) { self = mode == .grid ? .grid : .edit }
    }

    private let bindings: [Section: [TourBoxInput: Action?]]
    private let haptics: [Section: [Haptics.Control: Haptics.Strength]]

    func action(for event: TourBoxEvent, in mode: Lightroom.Mode) -> Action? {
        guard !event.isRelease, let input = event.input else { return nil }
        return action(for: input, in: mode)
    }

    func action(for input: TourBoxInput, in mode: Lightroom.Mode) -> Action? {
        (bindings[Section(mode)]?[input] ?? bindings[.default]?[input]) ?? nil
    }

    func haptics(in mode: Lightroom.Mode) -> Haptics {
        var result = Haptics()
        for control in Haptics.Control.allCases {
            result[control] = haptics[Section(mode)]?[control] ?? haptics[.default]?[control] ?? .off
        }
        return result
    }

    private enum CodingKeys: CodingKey { case bindings, haptics }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func unknown(_ message: String, in key: CodingKeys = .bindings) -> DecodingError {
            .dataCorruptedError(forKey: key, in: container, debugDescription: message)
        }
        var bindings: [Section: [TourBoxInput: Action?]] = [:]
        for (sectionName, actions) in try container.decode([String: [String: Action?]].self, forKey: .bindings) {
            guard let section = Section(rawValue: sectionName) else { throw unknown("Unknown mode \"\(sectionName)\"") }
            bindings[section] = [:]
            for (name, action) in actions {
                guard let input = TourBoxInput(rawValue: name) else {
                    throw unknown("Unknown TourBox input \"\(name)\" in \"\(sectionName)\"")
                }
                // Assigning nil with a subscript would remove the key.
                bindings[section]!.updateValue(action, forKey: input)
            }
        }
        self.bindings = bindings

        var haptics: [Section: [Haptics.Control: Haptics.Strength]] = [:]
        let sections = try container.decodeIfPresent([String: [String: String]].self, forKey: .haptics) ?? [:]
        for (sectionName, strengths) in sections {
            guard let section = Section(rawValue: sectionName) else {
                throw unknown("Unknown mode \"\(sectionName)\"", in: .haptics)
            }
            for (name, value) in strengths {
                guard let control = Haptics.Control(rawValue: name) else {
                    throw unknown("Unknown control \"\(name)\" in \"\(sectionName)\"", in: .haptics)
                }
                guard let strength = Haptics.Strength(rawValue: value) else {
                    throw unknown("Unknown strength \"\(value)\" for \"\(name)\" in \"\(sectionName)\"", in: .haptics)
                }
                haptics[section, default: [:]][control] = strength
            }
        }
        self.haptics = haptics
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

    /// The path of a file for display, with the home directory shortened to "~".
    static func displayPath(of url: URL) -> String { (url.path as NSString).abbreviatingWithTildeInPath }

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
          //   "default": in every mode
          //   "edit":    only in edit mode, where sliders are moved
          //   "grid":    only in grid mode, where a photo is selected
          //
          // "edit" and "grid" take precedence over "default".
          //
          // Actions:
          //   "focus.up", "focus.down", "focus.left", "focus.right": select another slider
          //   "value.reset": reset the selected slider to its default
          //   { "value.change": 5 }: move the selected slider by 5 steps (negative: decrease)
          //   "mode.toggle": switch between edit mode and grid mode
          //   "mode.edit", "mode.grid": switch to edit mode / grid mode
          //   "photo.prev", "photo.next": select the previous / next photo
          //   "photo.up", "photo.down": select the photo above / below (grid mode only)
          //   "flag.toggleReject": set or remove the reject flag of the photo
          //   "view.toggleFilmstrip": show or hide the filmstrip (edit mode only)
          //   "view.toggleOriginal": show or hide the original photo (edit mode only)
          //
          // The "TourBox Input Monitor" window shows the name of each input.
          "bindings": {
            "default": {
              "up.click": null,
              "down.click": null,
              "left.click": null,
              "right.click": null,

              "scroll.up": null,
              "scroll.down": null,
              "scroll.click": null,

              "knob.right": null,
              "knob.left": null,
              "knob.click": null,

              "dial.right": "photo.next",
              "dial.left": "photo.prev",
              "dial.click": null,

              "tall.click": null,
              "short.click": null,
              "top.click": "flag.toggleReject",
              "side.click": "mode.toggle",

              "c1.click": "mode.grid",
              "c2.click": "mode.edit",
              "tour.click": null,
            },

            "edit": {
              "up.click": "focus.up",
              "down.click": "focus.down",
              "left.click": "focus.left",
              "right.click": "focus.right",

              "scroll.up": "focus.up",
              "scroll.down": "focus.down",

              "knob.right": { "value.change": 1 },
              "knob.left": { "value.change": -1 },

              "tall.click": "view.toggleFilmstrip",
              "short.click": "view.toggleOriginal",
              "tour.click": "value.reset",
            },

            "grid": {
              "left.click": "photo.prev",
              "right.click": "photo.next",

              "scroll.up": "photo.up",
              "scroll.down": "photo.down",

              "knob.right": "photo.next",
              "knob.left": "photo.prev",
            },
          },

          // How strongly TourBox vibrates when a control is turned: "off", "weak" or "strong".
          // "edit" and "grid" can be added here too, and take precedence over "default".
          "haptics": {
            "default": {
              "knob": "off",
              "scroll": "off",
              "dial": "off",
            },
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
        let path = context.codingPath.map(\.stringValue).joined(separator: " > ")  // names contain dots
        let cause = (context.underlyingError as NSError?)?.userInfo[NSDebugDescriptionErrorKey] as? String
        return [path, cause ?? context.debugDescription].filter { !$0.isEmpty }.joined(separator: ": ")
    }
}
