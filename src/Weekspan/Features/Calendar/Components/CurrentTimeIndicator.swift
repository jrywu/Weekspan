import SwiftUI
import WeekViewKit

struct CurrentTimeIndicator: View {
    let dayCount: Int
    let activeIndex: Int
    let y: CGFloat
    @Environment(\.weekspanScheme) private var scheme

    var body: some View {
        let nowColor = Color(scheme.tokens.now)
        GeometryReader { proxy in
            let columnWidth = proxy.size.width / CGFloat(max(1, dayCount))
            Rectangle()
                .fill(nowColor.opacity(0.6))
                .frame(height: 1)
                .offset(y: y)
            Rectangle()
                .fill(nowColor)
                .frame(width: columnWidth, height: 2)
                .offset(x: CGFloat(activeIndex) * columnWidth, y: y - 0.5)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
