/// What a TourBox input does. In settings.json, an action is either a name
/// such as "focusUp" or an object such as { "changeValue": 5 }.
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
}

extension Action: Decodable {
    private static let named: [String: Action] = [
        "focusUp": .focusUp, "focusDown": .focusDown, "focusLeft": .focusLeft, "focusRight": .focusRight,
        "resetValue": .resetValue,
        "toggleMode": .toggleMode, "showGrid": .showGrid, "showEdit": .showEdit,
        "nextPhoto": .nextPhoto, "previousPhoto": .previousPhoto,
        "photoUp": .photoUp, "photoDown": .photoDown,
        "toggleReject": .toggleReject,
    ]

    private enum CodingKeys: CodingKey { case changeValue }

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
        }
    }
}
