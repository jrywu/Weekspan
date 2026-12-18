import WidgetKit
import SwiftUI

@main
struct WeekspanWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NextEventsWidget()
        TodayAgendaWidget()
        WorkWeekWidget()
        LockScreenRectangularWidget()
        LockScreenCircularWidget()
        NextEventLiveActivity()
    }
}
