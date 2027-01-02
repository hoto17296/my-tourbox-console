/// What a TourBox input does. In settings.json, an action is either a name
/// such as "focus.up" or an object such as { "value.change": 5 }.
enum Action: Equatable {
    case focusUp, focusDown, focusLeft, focusRight
    case resetValue
    /// Moves the focused slider by this many steps.
    case changeValue(Int)
    case toggleMode, showGrid, showEdit
    case nextPhoto, previousPhoto
    /// Select the photo above / below. These only work in grid mode.
    case photoUp, photoDown
    /// Sets or removes the reject flag of the selected photo.
    case toggleReject
    /// Show or hide the filmstrip / the original photo. These only work in edit mode.
    case toggleFilmstrip, toggleOriginal
}

extension Action: Decodable {
    private static let named: [String: Action] = [
        "focus.up": .focusUp, "focus.down": .focusDown, "focus.left": .focusLeft, "focus.right": .focusRight,
        "value.reset": .resetValue,
        "mode.toggle": .toggleMode, "mode.edit": .showEdit, "mode.grid": .showGrid,
        "photo.prev": .previousPhoto, "photo.next": .nextPhoto, "photo.up": .photoUp, "photo.down": .photoDown,
        "flag.toggleReject": .toggleReject,
        "view.toggleFilmstrip": .toggleFilmstrip, "view.toggleOriginal": .toggleOriginal,
    ]

    private enum CodingKeys: String, CodingKey { case changeValue = "value.change" }

    init(from decoder: any Decoder) throws {
        if let container = try? decoder.singleValueContainer(), let name = try? container.decode(String.self) {
            guard let action = Self.named[name] else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown action \"\(name)\"")
            }
            self = action
        } else {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self = .changeValue(try container.decode(Int.self, forKey: .changeValue))
        }
    }
}

extension Lightroom {
    func perform(_ action: Action) {
        switch action {
        case .focusUp: moveFocus(.up)
        case .focusDown: moveFocus(.down)
        case .focusLeft: moveFocus(.left)
        case .focusRight: moveFocus(.right)
        case .resetValue: resetFocused()
        case .changeValue(let steps): nudgeFocused(steps: steps)
        case .toggleMode: show(mode == .grid ? .edit : .grid)
        case .showGrid: show(.grid)
        case .showEdit: show(.edit)
        case .nextPhoto: selectPhoto(.nextPhoto)
        case .previousPhoto: selectPhoto(.previousPhoto)
        case .photoUp: movePhoto(.up)
        case .photoDown: movePhoto(.down)
        case .toggleReject: toggleReject()
        case .toggleFilmstrip: choose(.filmstrip)
        case .toggleOriginal: choose(.original)
        }
    }
}
