import Foundation

public enum AppLanguage: String, CaseIterable, Sendable {
    case system = ""
    case english = "en"
    case traditionalChinese = "zh-Hant"
    case simplifiedChinese = "zh-Hans"
    case japanese = "ja"
    case korean = "ko"
    case spanish = "es"
    case french = "fr"
    case german = "de"
    case portuguese = "pt-BR"

    public static let key = "preferences.language"

    public var locale: Locale {
        self == .system ? .autoupdatingCurrent : Locale(identifier: rawValue)
    }

    public var name: String {
        switch self {
        case .system: "Follow System"
        case .english: "English"
        case .traditionalChinese: "繁體中文"
        case .simplifiedChinese: "简体中文"
        case .japanese: "日本語"
        case .korean: "한국어"
        case .spanish: "Español"
        case .french: "Français"
        case .german: "Deutsch"
        case .portuguese: "Português (Brasil)"
        }
    }

    public static func current(in defaults: UserDefaults = AppGroup.defaults) -> Self {
        Self(rawValue: defaults.string(forKey: key) ?? "") ?? .system
    }
}
