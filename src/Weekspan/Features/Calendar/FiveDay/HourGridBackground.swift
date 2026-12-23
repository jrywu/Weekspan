import SwiftUI
import WeekViewKit

struct HourGridBackground: View {
    let metrics: HourGridMetrics
    let days: [Date]
    let todayIndex: Int?
    // Hidden days take the style of the page they slide beside.
    let pageDayCount: Int
    @Environment(\.weekspanScheme) private var scheme

    var body: some View {
        Canvas { ctx, size in
            let lineRGBA = scheme.tokens.rule
            let lineColor = Color(red: lineRGBA.red, green: lineRGBA.green, blue: lineRGBA.blue)
            let dayCount = days.count
            if pageDayCount == 7 {
                let width = size.width / CGFloat(dayCount)
                for (index, day) in days.enumerated() where Calendar.current.isDateInWeekend(day) {
                    let rect = CGRect(x: CGFloat(index) * width, y: 0, width: width, height: size.height)
                    ctx.fill(Path(rect), with: .color(Color(scheme.tokens.label).opacity(0.06)))
                }
            }
            if let todayIndex, pageDayCount > 1 {
                let todayRGBA = scheme.tokens.today
                let columnWidth = size.width / CGFloat(dayCount)
                ctx.fill(
                    Path(CGRect(x: CGFloat(todayIndex) * columnWidth, y: 0, width: columnWidth, height: size.height)),
                    with: .color(Color(todayRGBA).opacity(pageDayCount <= 3 ? 0.25 : 0.65))
                )
            }

            let hourCount = metrics.totalHours
            for index in 0...hourCount {
                let y = CGFloat(index) * metrics.hourHeight
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: size.width, y: y))
                ctx.stroke(line, with: .color(lineColor), lineWidth: 0.5)
            }

            guard dayCount > 0 else { return }
            let columnWidth = size.width / CGFloat(dayCount)
            for column in 0..<dayCount {
                let x = CGFloat(column) * columnWidth
                var line = Path()
                line.move(to: CGPoint(x: x, y: 0))
                line.addLine(to: CGPoint(x: x, y: size.height))
                ctx.stroke(line, with: .color(lineColor), lineWidth: 0.5)
            }
        }
    }
}
