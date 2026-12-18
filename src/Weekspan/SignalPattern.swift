import SwiftUI
import WeekViewKit

private struct WeekspanSchemeKey: EnvironmentKey {
    static let defaultValue = AppScheme.bone
}

extension EnvironmentValues {
    @Entry var showLunarDates = false

    var weekspanScheme: AppScheme {
        get { self[WeekspanSchemeKey.self] }
        set { self[WeekspanSchemeKey.self] = newValue }
    }
}

struct SignalPattern: View {
    let seed: String

    var body: some View {
        Canvas { context, size in
            let spacing = CGFloat(5 + abs(seed.hashValue % 4))
            for x in stride(from: -size.height, through: size.width, by: spacing) {
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                context.stroke(path, with: .color(.black.opacity(0.24)), lineWidth: 1)
            }
        }
        .allowsHitTesting(false)
    }
}

extension Color {
    init(_ value: ColorRGBA) {
        self.init(red: value.red, green: value.green, blue: value.blue, opacity: value.alpha)
    }
}
