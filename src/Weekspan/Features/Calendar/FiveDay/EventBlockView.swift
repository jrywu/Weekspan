import SwiftUI
import WeekViewKit
import UIKit

struct EventBlockView: View {
    let event: CalendarEvent
    let state: WeekViewState
    let eventStore: any EventStoreClient
    @ScaledMetric(relativeTo: .caption2) private var typeScale: CGFloat = 1
    @Environment(\.weekspanScheme) private var scheme

    var body: some View {
        let isDragging = state.pendingDrag?.eventID == event.id
        let dragOffset = isDragging ? CGFloat(state.pendingDrag?.minuteOffset ?? 0) * (state.hourHeight / 60.0) : 0
        let dragX = isDragging ? CGFloat(state.pendingDrag?.dayOffset ?? 0) * state.dayColumnWidth : 0
        let overlap = state.overlapPresentation(for: event)

        let palette = EventPalette(color: event.calendarColor, scheme: scheme)
        GeometryReader { proxy in
            let size = proxy.size
            if overlap.count > 0 {
                Text("+\(overlap.count)")
                    .font(.system(size: typeScale * (11), weight: .bold))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(.leading, 3)
            } else if !state.compactMode, size.width >= 21, size.height >= 18 {
                eventText(in: size)
            }
        }
        .clipped()
        .foregroundStyle(Color(palette.text))
        .background(Color(palette.fill))
        .overlay {
            if scheme == .signal { SignalPattern(seed: event.calendarID).opacity(0.45) }
        }
        .overlay(alignment: .leading) {
            Capsule().fill(Color(event.calendarColor))
                .frame(width: 3)
                .padding(.vertical, 3)
                .padding(.leading, 2)
        }
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .opacity(isDragging ? 0.7 : 1)
        .padding(.horizontal, 1)
        .padding(.vertical, 1)
        .overlay(alignment: .topTrailing) {
            if isDragging, let drag = state.pendingDrag {
                let time = event.start.addingTimeInterval(Double(drag.minuteOffset) * 60)
                Text(time, style: .time)
                    .font(.caption.bold())
                    .padding(4)
                    .background(.regularMaterial, in: Capsule())
            }
        }
        .scaleEffect(isDragging ? 0.97 : 1.0)
        .offset(x: dragX, y: dragOffset)
        .opacity(overlap.hidden ? 0 : 1)
        .contentShape(EventHitArea())
        .allowsHitTesting(!overlap.hidden)
        .onTapGesture {
            if overlap.count > 0 { state.openOverlapList(containing: event) }
            else { state.openDetail(eventID: event.id) }
        }
        .gesture(EventMoveGesture(
            began: { state.beginDrag(eventID: event.id, blockStart: event.start) },
            moved: updateDrag,
            ended: { Task { await state.commitDrag(using: eventStore) } },
            cancelled: state.cancelDrag
        ))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func eventText(in size: CGSize) -> some View {
        let narrow = size.width < 52
        let split = size.width < 30
        let wide = size.width >= 104
        return VStack(alignment: .leading, spacing: wide ? 2 : 1) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(event.title)
                    .font(.system(size: typeScale * (split ? 9 : narrow ? 10 : wide ? 12 : 11), weight: .semibold))
                    .lineLimit(wide && size.height >= 74 ? 2 : nil)
                if wide && !event.recurrenceRules.isEmpty {
                    Spacer(minLength: 0)
                    Image(systemName: "repeat").font(.caption2)
                }
            }
            .layoutPriority(2)
            if wide && size.height >= 56, let location = event.location, !location.isEmpty {
                Label(location, systemImage: "mappin.and.ellipse")
                    .labelStyle(.titleAndIcon)
                    .lineLimit(1)
            }
            if size.height >= 43 && size.width >= 44 {
                if wide {
                    Label {
                        Text(event.start..<event.end, format: .interval.hour().minute())
                    } icon: { Image(systemName: "clock") }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .layoutPriority(1)
                } else {
                    Text(event.start, style: .time)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
            if !wide && !narrow && size.height >= 60, let location = event.location, !location.isEmpty {
                Text(location).lineLimit(3)
            }
        }
        .font(.system(size: typeScale * (wide ? 11 : 10)))
        .padding(.leading, split ? 6 : 8)
        .padding(.trailing, split ? 1 : 2)
        .padding(.vertical, 2)
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func updateDrag(_ translation: CGSize) {
        let minutes = Int((translation.height * 60 / state.hourHeight).rounded())
        let days = Int((translation.width / max(1, state.dayColumnWidth)).rounded())
        state.updateDrag(byMinutes: minutes, byDays: days)
    }

    private var accessibilityText: Text {
        let time = event.isAllDay
            ? Text("All day")
            : Text("\(Text(event.start, style: .time)) to \(Text(event.end, style: .time))")
        let summary = Text("\(event.title), \(time), \(event.calendarName)")
        return event.recurrenceRules.isEmpty ? summary : Text("\(summary), \(Text("Repeating event"))")
    }
}

// A split week column can be narrower than 30 points. Extending it
// sideways would let the next event intercept even a center tap.
private struct EventHitArea: Shape {
    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: 0, dy: min(0, (rect.height - 44) / 2)))
    }
}

/// Track the finger in window coordinates. The block moves in 15-minute jumps
/// during a drag, so measuring against its changing frame loses part of the drag.
private struct EventMoveGesture: UIGestureRecognizerRepresentable {
    let began: () -> Void
    let moved: (CGSize) -> Void
    let ended: () -> Void
    let cancelled: () -> Void

    final class Coordinator {
        var start: CGPoint?
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let gesture = UILongPressGestureRecognizer()
        gesture.minimumPressDuration = 0.4
        return gesture
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let point = recognizer.location(in: recognizer.view?.window)
        switch recognizer.state {
        case .began:
            context.coordinator.start = point
            began()
        case .changed, .ended:
            guard let start = context.coordinator.start else { return }
            moved(CGSize(width: point.x - start.x, height: point.y - start.y))
            if recognizer.state == .ended {
                context.coordinator.start = nil
                ended()
            }
        case .cancelled, .failed:
            if context.coordinator.start != nil { cancelled() }
            context.coordinator.start = nil
        default: break
        }
    }
}
