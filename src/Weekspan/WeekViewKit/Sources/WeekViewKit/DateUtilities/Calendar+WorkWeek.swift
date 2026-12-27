import Foundation

extension Calendar {
    /// Midnight of the day `offset` days away. Where the clocks go forward at midnight,
    /// that day starts at 01:00, and plain date math would carry 01:00 into later days.
    public func dayStart(_ offset: Int, daysFrom date: Date) -> Date {
        guard let day = self.date(byAdding: .day, value: offset, to: startOfDay(for: date)) else { return date }
        return startOfDay(for: day)
    }

    /// Calendar days between two dates. Measured at noon, because a day can start at 01:00.
    public func dayCount(from start: Date, to end: Date) -> Int {
        func noon(_ date: Date) -> Date { self.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date }
        return dateComponents([.day], from: noon(start), to: noon(end)).day ?? 0
    }

    public func monthGridDayStarts(containing date: Date) -> [Date] {
        guard let month = dateInterval(of: .month, for: date),
              let firstWeek = dateInterval(of: .weekOfYear, for: month.start) else { return [] }
        return (0..<42).compactMap {
            self.date(byAdding: .day, value: $0, to: firstWeek.start).map(startOfDay(for:))
        }
    }

    /// Reconcile older independent span and switch settings. Prefer the selected
    /// days, then local workdays, then Saturday before Sunday for a Mon–Sat week.
    public func spanWeekdays(length: Int, selected: Set<Int>) -> Set<Int> {
        let count = min(7, max(5, length))
        if selected.count == count, selected.isSubset(of: 1...7) { return selected }
        let reference = Date(timeIntervalSince1970: 1_704_067_200)
        let workdays = Set((0..<7).compactMap { offset -> Int? in
            guard let day = date(byAdding: .day, value: offset, to: reference),
                  !isDateInWeekend(day) else { return nil }
            return component(.weekday, from: day)
        })
        let order = [2, 3, 4, 5, 6, 7, 1]
        let priority = order.filter(workdays.contains) + order.filter { !workdays.contains($0) }
        let choices = priority.filter(selected.contains) + priority.filter { !selected.contains($0) }
        return Set(choices.prefix(count))
    }

    public func spanDayStarts(
        containing date: Date,
        length requestedLength: Int,
        workdayWeekdays: Set<Int>
    ) -> [Date] {
        guard let week = dateInterval(of: .weekOfYear, for: date) else { return [] }
        let length = min(7, max(5, requestedLength))
        let weekDays = (0..<7).compactMap { offset in
            self.date(byAdding: .day, value: offset, to: week.start).map(startOfDay(for:))
        }
        let selected = spanWeekdays(length: length, selected: workdayWeekdays)
        return weekDays.filter { selected.contains(component(.weekday, from: $0)) }
    }

    /// Today and the days after it, when today is on the weekend or is not a chosen day.
    /// As many days as chosen, in calendar order. Nil when the normal week is shown instead.
    public func weekFromToday(_ today: Date, length: Int, workdayWeekdays: Set<Int>) -> [Date]? {
        let selected = spanWeekdays(length: length, selected: workdayWeekdays)
        guard selected.count < 7,
              isDateInWeekend(today) || !selected.contains(component(.weekday, from: today)) else { return nil }
        let days = (0..<selected.count).map { dayStart($0, daysFrom: today) }
        return days == spanDayStarts(containing: today, length: length, workdayWeekdays: workdayWeekdays) ? nil : days
    }

    /// A day in each of the two normal weeks around `weekFromToday`, never today itself.
    /// The later week is the first with a chosen day after those on screen, so a swipe skips none.
    public func weeksAroundToday(_ days: [Date], length: Int, workdayWeekdays: Set<Int>) -> (before: Date, after: Date)? {
        guard let today = days.first, let last = days.last else { return nil }
        func week(_ offset: Int) -> [Date] {
            spanDayStarts(containing: dayStart(offset * 7, daysFrom: today), length: length, workdayWeekdays: workdayWeekdays)
        }
        let next = (week(0).last ?? today) > last ? 0 : 1
        guard let before = week(next - 1).first(where: { $0 != today }),
              let after = week(next).first(where: { $0 != today }) else { return nil }
        return (before, after)
    }

    /// Every day after the earlier page and before the later one, in calendar
    /// order. A day hidden between two shown days of the same page is not part of it.
    public func hiddenDayStarts(between page: [Date], and other: [Date]) -> [Date] {
        guard let start = page.first, let otherStart = other.first else { return [] }
        let (earlier, later) = start < otherStart ? (page, other) : (other, page)
        guard let last = earlier.last, let end = later.first else { return [] }
        var days: [Date] = []
        var next = date(byAdding: .day, value: 1, to: last).map(startOfDay(for:))
        while let day = next, day < end {
            days.append(day)
            next = date(byAdding: .day, value: 1, to: day).map(startOfDay(for:))
        }
        return days
    }

    /// Day-start dates for each workday in the week containing `date`.
    ///
    /// Returned in calendar order (Sunday = 1 through Saturday = 7), filtered
    /// to the days marked work in `config`. Suitable for column ordering in
    /// the multi-day grid.
    public func workWeekDayStarts(containing date: Date, config: WorkWeekConfig) -> [Date] {
        guard let weekRange = dateInterval(of: .weekOfYear, for: date) else { return [] }
        let weekStart = weekRange.start
        return (0..<7).compactMap { offset -> Date? in
            guard let day = self.date(byAdding: .day, value: offset, to: weekStart) else { return nil }
            let weekday = component(.weekday, from: day)
            guard config.workdayWeekdays.contains(weekday) else { return nil }
            return startOfDay(for: day)
        }
    }

    /// Start of the first workday in the week containing `date`.
    public func workWeekStart(for date: Date, config: WorkWeekConfig) -> Date {
        workWeekDayStarts(containing: date, config: config).first ?? startOfDay(for: date)
    }

    /// Date interval spanning the first workday's start through the end of the
    /// last workday in the week containing `date`. Excludes weekend days that
    /// were not selected, but the interval is contiguous in time and so will
    /// include any non-work day that falls between two work days.
    public func workWeekInterval(containing date: Date, config: WorkWeekConfig) -> DateInterval {
        let starts = workWeekDayStarts(containing: date, config: config)
        guard let first = starts.first, let last = starts.last else {
            let dayStart = startOfDay(for: date)
            return DateInterval(start: dayStart, duration: 86_400)
        }
        let lastEnd = self.date(byAdding: .day, value: 1, to: last) ?? last.addingTimeInterval(86_400)
        return DateInterval(start: first, end: lastEnd)
    }

    /// Same week containing `date`, advanced by `weeks`. Negative goes back.
    public func shiftWeek(_ weeks: Int, of date: Date) -> Date {
        self.date(byAdding: .weekOfYear, value: weeks, to: date) ?? date
    }
}
