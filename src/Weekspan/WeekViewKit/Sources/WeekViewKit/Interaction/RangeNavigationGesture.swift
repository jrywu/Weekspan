import Foundation

public enum RangeNavigationAction: Sendable, Equatable {
    case none, previous, next
}

public enum RangeNavigationGesture {
    public static func action(
        translationX: Double,
        predictedX: Double,
        translationY: Double,
        startX: Double
    ) -> RangeNavigationAction {
        let horizontal = abs(predictedX) > abs(translationX) ? predictedX : translationX
        guard abs(horizontal) >= 36, abs(horizontal) > abs(translationY) * 1.1 else { return .none }
        guard !(horizontal > 0 && startX < 24) else { return .none }
        return horizontal < 0 ? .next : .previous
    }
}
