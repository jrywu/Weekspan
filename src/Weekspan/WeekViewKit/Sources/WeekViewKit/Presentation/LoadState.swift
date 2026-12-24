import Foundation

public enum LoadState: Sendable, Equatable {
    case loading
    case emptyByDesign
    case emptyByPermission
    case writeFailure
    case storeUnavailable
}

public enum PresentationFailure: Sendable, Equatable {
    case write
    case move(MoveRejection?)
    case unsafeOccurrenceDeletion
    case storeUnavailable

    public var message: String {
        switch self {
        case .write: return "Couldn’t save your changes."
        case .move(.changed): return "The event changed or was removed. Check the calendar and try again."
        case .move(.allDay): return "Open the all-day event to change its date."
        case .move(.detached): return "Only this occurrence can be moved."
        case .move(.readOnly): return "This calendar is read-only."
        case .move(.notOrganizer): return "Only the organizer can change this meeting. You can still change the alert."
        case .move(nil): return "Couldn’t move the event. Please try again."
        case .unsafeOccurrenceDeletion:
            return "Nothing was deleted. Deleting only this last event could also remove an earlier edit. To end the series here, reopen it and choose All future events."
        case .storeUnavailable: return "Calendar data is unavailable."
        }
    }
}
