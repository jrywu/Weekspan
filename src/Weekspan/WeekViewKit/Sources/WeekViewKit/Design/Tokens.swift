import Foundation

public enum DesignColor {
    public static let acid = ColorRGBA(hex: "D9F548")
    public static let olive = ColorRGBA(hex: "5F7000")
    public static let acidLight = ColorRGBA(hex: "C3DE3C")
    public static let bone = ColorRGBA(hex: "F7F8F2")
    public static let ink = ColorRGBA(hex: "15181D")
    public static let ink88 = ColorRGBA(hex: "313337")
    public static let nowRed = ColorRGBA(hex: "E8433F")
    public static let white = ColorRGBA(hex: "FFFFFF")
}

public enum EventTitleColor {
    public static func forBackground(_ background: ColorRGBA) -> ColorRGBA {
        let ink = ColorRGBA(hex: "000000")
        let white = DesignColor.white
        return ink.contrastRatio(with: background) >= white.contrastRatio(with: background) ? ink : white
    }
}

extension ColorRGBA {
    public init(hex: String) {
        let value = UInt64(hex, radix: 16) ?? 0
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    public var hex: String {
        String(
            format: "%02X%02X%02X",
            Int((red * 255).rounded()),
            Int((green * 255).rounded()),
            Int((blue * 255).rounded())
        )
    }

    public func contrastRatio(with other: ColorRGBA) -> Double {
        let lighter = max(relativeLuminance, other.relativeLuminance)
        let darker = min(relativeLuminance, other.relativeLuminance)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private var relativeLuminance: Double {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

/// Use the calendar hue for the edge, a light wash for the surface and
/// a contrasting shade of the same hue for text, including in Dusk.
public struct EventPalette {
    public let fill: ColorRGBA
    public let text: ColorRGBA

    public init(color: ColorRGBA, scheme: AppScheme) {
        func mix(with base: ColorRGBA, fraction: Double) -> ColorRGBA {
            ColorRGBA(
                red: base.red + (color.red - base.red) * fraction,
                green: base.green + (color.green - base.green) * fraction,
                blue: base.blue + (color.blue - base.blue) * fraction
            )
        }
        let surface = mix(with: scheme.tokens.ground, fraction: 0.20)
        let ink = EventTitleColor.forBackground(surface)
        let tinted = mix(with: ink, fraction: 0.43)
        fill = surface
        text = tinted.contrastRatio(with: surface) >= 4.5 ? tinted : ink
    }
}
