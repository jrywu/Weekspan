import SwiftUI
import UIKit
import WeekViewKit

// Decide the axis before the scroll view starts tracking. A simultaneous
// DragGesture lets even a small vertical component move the hour grid.
private struct RangePan: UIGestureRecognizerRepresentable {
    let update: (CGFloat, RangeNavigationAction?) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return false }
            let delta = pan.translation(in: pan.view)
            return abs(delta.x) > abs(delta.y) * 1.1
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard let scroll = other.view as? UIScrollView else { return false }
            return other === scroll.panGestureRecognizer
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let delta = pan.translation(in: pan.view)
        switch pan.state {
        case .began, .changed:
            update(delta.x, nil)
        case .ended:
            update(delta.x, RangeNavigationGesture.action(
                translationX: delta.x,
                predictedX: delta.x + pan.velocity(in: pan.view).x * 0.15,
                translationY: delta.y,
                startX: pan.location(in: pan.view).x - delta.x
            ))
        case .cancelled:
            // Keep the last position so the page slides back instead of jumping.
            update(delta.x, RangeNavigationAction.none)
        default: break
        }
    }
}

// Render the adjacent dates inside the same vertical scroll view as the current page.
struct RangeSlide {
    var offset: CGFloat = 0
    let direction: Int
    let neighbor: WeekViewState?
    // Fixed for the whole swipe, so no date math repeats on every frame.
    let layout: RangeSlideLayout

    init(direction: Int = 0, neighbor: WeekViewState? = nil) {
        self.direction = direction
        self.neighbor = neighbor
        layout = RangeSlideLayout(pageDays: neighbor?.visibleDayStarts.count ?? 1,
                                  hiddenDays: neighbor?.hiddenDays?.visibleDayStarts.count ?? 0)
    }
}

private struct PageTranslation: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: size.width * animatableData, y: 0))
    }
}

extension View {
    /// Draw the hidden days and the adjacent page beside the current one, then move them together.
    func sliding<Preview: View>(_ slide: RangeSlide, @ViewBuilder preview: @escaping (WeekViewState) -> Preview) -> some View {
        overlay(alignment: .topLeading) {
            if let page = slide.neighbor {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let layout = slide.layout
                    if let hidden = page.hiddenDays {
                        preview(hidden)
                            .frame(width: width * layout.gap, height: geometry.size.height, alignment: .top)
                            .offset(x: slide.direction > 0 ? width : -width * layout.gap)
                    }
                    preview(page)
                        .frame(width: width, height: geometry.size.height, alignment: .top)
                        .offset(x: width * layout.travel * CGFloat(slide.direction))
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .modifier(PageTranslation(animatableData: slide.offset))
        .clipped()
    }
}

struct RangePager<Content: View>: View {
    let state: WeekViewState
    let eventStore: any EventStoreClient
    @ViewBuilder let content: (RangeSlide) -> Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var slide = RangeSlide()
    @State private var width: CGFloat = 1
    @State private var settling = false
    // Loaded ahead of the swipe, so hidden days arrive with their events.
    @State private var pages: [Int: WeekViewState] = [:]
    // A swipe can start before the previous one has settled.
    @State private var dragOrigin: CGFloat = 0
    @State private var queued: RangeNavigationAction?
    @State private var pagedAnchor: Date?

    var body: some View {
        content(slide)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max(1, $0) }
            .gesture(RangePan(update: move))
            .accessibilityScrollAction { edge in
                guard !settling, slide.neighbor == nil else { return }
                switch edge {
                case .leading: state.goPrevious()
                case .trailing: state.goNext()
                default: break
                }
            }
            .task(id: slide.neighbor?.weekAnchor) {
                if let page = slide.neighbor, page.loadRevision == 0 { await page.loadPage(using: eventStore) }
            }
            .task(id: state.loadRevision) { await loadAdjacentPages() }
            .onChange(of: state.weekAnchor) { _, anchor in
                // Today and links interrupt a swipe. The pager's own change has already settled.
                if anchor != pagedAnchor { reset() }
                pagedAnchor = nil
            }
            .onChange(of: state.viewMode) { reset() }
            .onChange(of: state.knownDay) { reset() }
            .onChange(of: settling) { _, active in
                guard !active, let action = queued else { return }
                queued = nil
                settle(action)
            }
    }

    private func reset() {
        // An empty animation replaces one still in flight, which would otherwise shift the new page.
        withAnimation(.linear(duration: 0)) { slide = RangeSlide() }
        settling = false
        queued = nil
        dragOrigin = 0
    }

    private func loadAdjacentPages() async {
        guard state.loadRevision > 0 else { return }
        for direction in [1, -1] {
            let page = state.adjacentPage(direction)
            await page.loadPage(using: eventStore)
            guard !Task.isCancelled else { return }
            pages[direction] = page
        }
    }

    private func show(_ direction: Int) {
        var page = state.adjacentPage(direction)
        if let loaded = pages[direction], loaded.visibleDayStarts == page.visibleDayStarts,
           loaded.weekAnchor == page.weekAnchor, loaded.hiddenCalendarIDs == page.hiddenCalendarIDs {
            page = loaded
            page.compactMode = state.compactMode
            page.hiddenDays?.compactMode = state.compactMode
        }
        slide = RangeSlide(direction: direction, neighbor: page)
    }

    private func move(_ distance: CGFloat, _ action: RangeNavigationAction?) {
        if settling {
            // Continue from here once the page is in place, or repeat a finished flick.
            dragOrigin = action == nil ? distance : 0
            if let action { queued = action }
            return
        }
        guard state.pendingDrag == nil else { reset(); return }
        let distance = distance - dragOrigin
        let direction = distance < 0 ? 1 : -1
        if distance != 0, slide.direction != direction { show(direction) }
        // The hour gutter stays pinned, so only the date columns travel.
        let pageWidth = state.viewMode.columnCount.map { CGFloat($0) * state.dayColumnWidth } ?? width
        if !reduceMotion { slide.offset = slide.layout.offset(distance: distance, pageWidth: pageWidth) }
        guard let action else { return }
        dragOrigin = 0
        settle(action)
    }

    private func settle(_ action: RangeNavigationAction) {
        if slide.neighbor == nil, action != .none { show(action == .next ? 1 : -1) }
        guard let page = slide.neighbor else { return }
        let commit = action == (slide.direction == 1 ? .next : .previous)
        settling = true
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.24), completionCriteria: .removed) {
            slide.offset = commit && !reduceMotion ? -CGFloat(slide.direction) * slide.layout.travel : 0
        } completion: {
            guard slide.neighbor === page else { return }
            if commit {
                pagedAnchor = page.weekAnchor
                state.showPage(page)
            }
            slide = RangeSlide()
            settling = false
        }
    }
}
