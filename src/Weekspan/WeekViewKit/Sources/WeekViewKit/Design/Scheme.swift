import Foundation

public enum InterfaceAppearance: Sendable { case light, dark }

public struct SchemeTokens: Sendable, Equatable {
    public let ground: ColorRGBA
    public let rule: ColorRGBA
    public let label: ColorRGBA
    public let today: ColorRGBA
    public let now: ColorRGBA
}

public enum AppScheme: String, CaseIterable, Sendable, Codable {
    case bone, dusk, paper, signal

    public static func resolve(explicit: AppScheme?, appearance: InterfaceAppearance) -> AppScheme {
        explicit ?? (appearance == .dark ? .dusk : .bone)
    }

    public var tokens: SchemeTokens {
        switch self {
        case .bone:
            return SchemeTokens(ground: .init(hex: "FFFFFF"), rule: .init(hex: "E4E6EA"), label: .init(hex: "63666D"), today: .init(hex: "EDF6FF"), now: .init(hex: "D92125"))
        case .dusk:
            return SchemeTokens(ground: .init(hex: "12150E"), rule: .init(hex: "242819"), label: .init(hex: "868C7C"), today: .init(hex: "1E2413"), now: .init(hex: "F05C57"))
        case .paper:
            return SchemeTokens(ground: .init(hex: "F6F2EA"), rule: .init(hex: "E5DDCF"), label: .init(hex: "6B6252"), today: .init(hex: "F2EBD2"), now: .init(hex: "C4453C"))
        case .signal:
            return SchemeTokens(ground: .init(hex: "FFFFFF"), rule: .init(hex: "D6DBE2"), label: .init(hex: "3D4654"), today: .init(hex: "FBFFE4"), now: .init(hex: "111111"))
        }
    }
}
