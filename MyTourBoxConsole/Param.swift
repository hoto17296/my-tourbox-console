import SwiftUI

/// A Lightroom develop slider. Values are in API units.
struct Param: Identifiable {
    /// Parameter name in the External Controller API.
    let id: String
    let label: LocalizedStringResource
    var range: ClosedRange<Double> = -100...100
    /// Resolution that values are rounded to.
    var precision = 1.0
    /// Change per key press, wheel notch or knob click.
    var step = 1.0
    /// nil when the real default is unknown.
    var defaultValue: Double? = 0
    /// Initial guess of (change in value) / (increment amount), refined at runtime.
    var amountScale = 1.0
    var format: (Double) -> String = { signed($0, digits: 0) }
    var track = Param.gray

    /// Rounds to the precision and clamps to the range.
    func quantize(_ value: Double) -> Double {
        min(range.upperBound, max(range.lowerBound, (value / precision).rounded() * precision))
    }
}

/// Lightroom-style signed number: "+ 0.74", "- 12", "0".
func signed(_ value: Double, digits: Int) -> String {
    let text = String(format: "%.\(digits)f", abs(value))
    if Double(text) == 0 { return text }
    return "\(value > 0 ? "+" : "-") \(text)"
}

extension Param {
    static let columns: [[Param]] = [
        [
            Param(id: "Exposure2012", label: "Exposure", range: -5...5, precision: 0.01, step: 0.05,
                  format: { signed($0, digits: 2) }),
            Param(id: "Contrast2012", label: "Contrast"),
            Param(id: "Highlights2012", label: "Highlights"),
            Param(id: "Shadows2012", label: "Shadows"),
            Param(id: "Whites2012", label: "Whites"),
            Param(id: "Blacks2012", label: "Blacks"),
        ],
        [
            // The API only knows a generic default, not the photo's as-shot value.
            // It reports 0...100 as the range, but accepts values down to -10 (1500 K).
            Param(id: "Temperature", label: "Temp", range: -10...100, precision: 0.01, step: 0.5,
                  defaultValue: nil, amountScale: 0.01,
                  format: { Int(kelvin($0).rounded()).formatted(.number.locale(Locale(identifier: "en_US"))) },
                  track: gradient((0x2C5AA0, 0), (0x8A8A6A, 0.5), (0xC8B432, 1))),
            // API 0...100 is shown as -150...+150.
            Param(id: "Tint", label: "Tint", range: 0...100, precision: 1 / 3, step: 1 / 3,
                  defaultValue: 50, amountScale: 0.01,
                  format: { signed(($0 - 50) * 3, digits: 0) },
                  track: gradient((0x2E8B3A, 0), (0x555555, 0.5), (0xA03AA8, 1))),
            Param(id: "Vibrance", label: "Vibrance",
                  track: gradient((0x444444, 0), (0x4A7A8A, 0.3), (0x5A9A5A, 0.5), (0xB0A030, 0.75), (0xB03030, 1))),
            Param(id: "Saturation", label: "Saturation",
                  track: gradient((0x444444, 0), (0x6A5A8A, 0.25), (0x4A8A7A, 0.5), (0xA0A030, 0.75), (0xB03030, 1))),
            Param(id: "Dehaze", label: "Dehaze", track: gradient((0xD8D8D8, 0), (0x1A1A1A, 1))),
            Param(id: "PostCropVignetteAmount", label: "Vignette"),
        ],
        [
            Param(id: "straightenAngle", label: "Straighten", range: -45...45, precision: 0.1, step: 0.1,
                  format: { signed($0, digits: 1) }, track: gradient((0x555555, 0), (0x555555, 1))),
        ],
    ]

    static let all = columns.flatMap(\.self)

    private static let gray = gradient((0x1A1A1A, 0), (0xD8D8D8, 1))

    private static func gradient(_ stops: (UInt32, Double)...) -> Gradient {
        Gradient(stops: stops.map { .init(color: Color(hex: $0.0), location: $0.1) })
    }

    /// Temperature in API units to Kelvin (piecewise linear, measured in Lightroom 10.1).
    static func kelvin(_ value: Double) -> Double {
        let table: [(Double, Double)] = [
            (-10, 1500), (-9, 1536), (-8, 1570), (-7, 1603), (-6, 1638), (-5, 1674), (-4, 1716), (-3, 1766),
            (-2.5, 1794), (-2, 1826), (-1.5, 1862), (-1, 1902), (-0.5, 1948),
            (0, 2000), (59, 7900), (69.5, 10000), (83.5, 17000), (100, 50000),
        ]
        let value = min(100, max(-10, value))
        let upper = max(1, table.firstIndex { value <= $0.0 } ?? table.count - 1)
        let (x0, k0) = table[upper - 1], (x1, k1) = table[upper]
        return k0 + (value - x0) / (x1 - x0) * (k1 - k0)
    }
}

enum Direction {
    case up, down, left, right

    /// Up/down follow the reading order across columns. Left/right jump to the
    /// same row in the adjacent column. Returns nil at the edges.
    func move(from id: String, in columns: [[String]]) -> String? {
        guard let column = columns.firstIndex(where: { $0.contains(id) }),
              let row = columns[column].firstIndex(of: id) else { return nil }
        let order = columns.flatMap(\.self)
        let index = order.firstIndex(of: id)!
        switch self {
        case .up: return index > 0 ? order[index - 1] : nil
        case .down: return index + 1 < order.count ? order[index + 1] : nil
        case .left, .right:
            let next = column + (self == .left ? -1 : 1)
            guard columns.indices.contains(next), !columns[next].isEmpty else { return nil }
            return columns[next][min(row, columns[next].count - 1)]
        }
    }
}
