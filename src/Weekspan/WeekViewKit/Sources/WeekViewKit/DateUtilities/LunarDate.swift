import Foundation

/// Chinese calendar labels for a civil day in the displayed time zone.
public struct LunarDate {
    public let full: String
    public let short: String

    public init(_ date: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .chinese)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.month, .day, .isLeapMonth], from: date)
        let months = ["正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "臘"]
        let days = ["初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
                    "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
                    "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"]
        guard let m = parts.month, let d = parts.day,
              (1...12).contains(m), (1...30).contains(d) else {
            full = ""
            short = ""
            return
        }
        let month = (parts.isLeapMonth == true ? "閏" : "") + months[m - 1] + "月"
        full = month + days[d - 1]
        short = d == 1 ? month : days[d - 1]
    }
}
