import SwiftUI

/// The picture of TourBox Elite, read from TourBoxElite.svg.
/// Supports only what that file uses: absolute M, L, H, C, Q and Z in paths, circles, and rounded rectangles.
struct TourBoxDrawing {
    struct Item {
        /// nil for parts that are not a control.
        let control: TourBoxControl?
        /// The outline of a control, as opposed to the lines drawn on it.
        let isShape: Bool
        let path: Path
        let fill: Color?
        let stroke: Color?
        let lineWidth: CGFloat
    }

    /// The items use the coordinates of this rectangle.
    let viewBox: CGRect
    private(set) var items: [Item] = []

    static let elite = try! TourBoxDrawing(svg: Data(contentsOf: Bundle.main.url(forResource: "TourBoxElite", withExtension: "svg")!))

    init(svg: Data) throws {
        guard let root = try XMLDocument(data: svg).rootElement(),
              let box = root.attribute(forName: "viewBox")?.stringValue?.split(separator: " ").compactMap({ Double($0) }),
              box.count == 4
        else { throw CocoaError(.fileReadCorruptFile) }
        viewBox = CGRect(x: box[0], y: box[1], width: box[2], height: box[3])
        add(root, inherited: [:])
    }

    /// The control at a point in the coordinates of `viewBox`.
    func control(at point: CGPoint) -> TourBoxControl? {
        items.last { $0.isShape && $0.path.contains(point) }?.control
    }

    private mutating func add(_ element: XMLElement, inherited: [String: String]) {
        var attributes = inherited
        for attribute in element.attributes ?? [] { attributes[attribute.name ?? ""] = attribute.stringValue }
        if let path = Self.path(of: element.name, attributes) {
            items.append(Item(
                control: attributes["id"].flatMap(TourBoxControl.init), isShape: attributes["class"] == "shape",
                path: path, fill: Self.color(attributes["fill"]), stroke: Self.color(attributes["stroke"]),
                lineWidth: Double(attributes["stroke-width"] ?? "") ?? 1))
        }
        for case let child as XMLElement in element.children ?? [] { add(child, inherited: attributes) }
    }

    private static func path(of name: String?, _ attributes: [String: String]) -> Path? {
        func number(_ key: String) -> Double { Double(attributes[key] ?? "") ?? 0 }
        switch name {
        case "path":
            return Path(svg: attributes["d"] ?? "")
        case "circle":
            let r = number("r")
            return Path(ellipseIn: CGRect(x: number("cx") - r, y: number("cy") - r, width: 2 * r, height: 2 * r))
        case "rect":
            let rect = CGRect(x: number("x"), y: number("y"), width: number("width"), height: number("height"))
            return Path(roundedRect: rect, cornerRadius: number("rx"), style: .circular)
        default:
            return nil
        }
    }

    private static func color(_ value: String?) -> Color? {
        guard let value, value.hasPrefix("#") else { return nil }
        return UInt32(value.dropFirst(), radix: 16).map(Color.init(hex:))
    }
}

private extension Path {
    /// Reads the `d` attribute of an SVG path with the commands M, L, H, C, Q and Z.
    init(svg: String) {
        self.init()
        for command in svg.matches(of: /([A-Z])([^A-Z]*)/) {
            let n = command.2.split { $0 == " " || $0 == "," }.compactMap { Double($0) }
            func point(_ i: Int) -> CGPoint { CGPoint(x: n[i], y: n[i + 1]) }
            switch command.1 {
            case "M": move(to: point(0))
            case "L": addLine(to: point(0))
            case "H": addLine(to: CGPoint(x: n[0], y: currentPoint!.y))
            case "C": addCurve(to: point(4), control1: point(0), control2: point(2))
            case "Q": addQuadCurve(to: point(2), control: point(0))
            case "Z": closeSubpath()
            default: assertionFailure("Unsupported SVG path command \(command.1)")
            }
        }
    }
}
