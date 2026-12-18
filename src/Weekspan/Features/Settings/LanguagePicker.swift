import SwiftUI
import WeekViewKit

enum LanguageStorage {
    static let defaults: UserDefaults = {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-WeekspanUITesting") {
            let defaults = UserDefaults(suiteName: "WeekspanUITests")!
            if !ProcessInfo.processInfo.arguments.contains("-KeepLanguage") {
                defaults.removeObject(forKey: AppLanguage.key)
            }
            return defaults
        }
        #endif
        return AppGroup.defaults
    }()
}

struct LanguagePicker: View {
    @AppStorage(AppLanguage.key, store: LanguageStorage.defaults) private var language = AppLanguage.system

    var body: some View {
        Picker("Language", selection: $language) {
            Text("Follow System").tag(AppLanguage.system)
            ForEach(AppLanguage.allCases.dropFirst(), id: \.self) { option in
                Text(verbatim: option.name).tag(option)
            }
        }
        .accessibilityIdentifier("appLanguage")
    }
}
