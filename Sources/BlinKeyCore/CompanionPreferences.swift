import Foundation

public enum CompanionStyle: String, Codable, CaseIterable, Sendable {
    case icon
    case dot

    public var title: String {
        switch self {
        case .icon: return "BlinKey icon"
        case .dot: return "Glowing dot"
        }
    }
}

public struct BlinkerColor: Codable, Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = min(max(red, 0), 1)
        self.green = min(max(green, 0), 1)
        self.blue = min(max(blue, 0), 1)
    }

    public var luminance: Double {
        0.2126 * red + 0.7152 * green + 0.0722 * blue
    }

    public var prefersDarkForeground: Bool {
        luminance > 0.56
    }

    public static let lime = BlinkerColor(red: 197 / 255, green: 238 / 255, blue: 121 / 255)
    public static let limeLightMode = BlinkerColor(red: 102 / 255, green: 162 / 255, blue: 24 / 255)

    public static let presets: [(name: String, color: BlinkerColor)] = [
        ("Lime", .lime),
        ("Green", BlinkerColor(red: 52 / 255, green: 199 / 255, blue: 89 / 255)),
        ("Blue", BlinkerColor(red: 77 / 255, green: 162 / 255, blue: 255 / 255)),
        ("Amber", BlinkerColor(red: 255 / 255, green: 184 / 255, blue: 51 / 255)),
        ("Coral", BlinkerColor(red: 255 / 255, green: 107 / 255, blue: 92 / 255)),
        ("Pink", BlinkerColor(red: 255 / 255, green: 105 / 255, blue: 180 / 255)),
    ]
}
