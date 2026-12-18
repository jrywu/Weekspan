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
        case .cancelled, .failed:
            update(0, RangeNavigationAction.none)
        default: break
        }
    }
}

// Render the adjacent dates inside the same vertical scroll view as the current page.
struct RangeSlide {
    var offset: CGFloat = 0
    var direction: Int = 0
    var neighbor: WeekViewState?
}

private struct PageTranslation: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: size.width * animatableData, y: 0))
    }
}

extension View {
    func sliding<Preview: View>(_ slide: RangeSlide, @ViewBuilder preview: @escaping (WeekViewState) -> Preview) -> some View {
        overlay(alignment: .topLeading) {
            if let page = slide.neighbor {
                GeometryReader { geometry in
                    preview(page)
                        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                        .offset(x: geometry.size.width * CGFloat(slide.direction))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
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
                if let page = slide.neighbor { await page.loadEvents(using: eventStore) }
            }
            .onChange(of: state.weekAnchor) { reset() }
            .onChange(of: state.viewMode) { reset() }
    }

    private func reset() {
        slide = RangeSlide()
        settling = false
    }

    private func move(_ distance: CGFloat, _ action: RangeNavigationAction?) {
        guard !settling else { return }
        guard state.pendingDrag == nil else { reset(); return }
        let direction = distance < 0 ? 1 : -1
        if distance != 0, slide.direction != direction {
            slide.direction = direction
            slide.neighbor = state.adjacentPage(direction)
        }
        // The hour gutter stays pinned, so only the date columns travel.
        let pageWidth = state.viewMode.columnCount.map { CGFloat($0) * state.dayColumnWidth } ?? width
        if !reduceMotion { slide.offset = min(1, max(-1, distance / max(1, pageWidth))) }
        guard let action, let page = slide.neighbor else { return }
        let commit = action == (slide.direction == 1 ? .next : .previous)
        settling = true
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.24), completionCriteria: .removed) {
            slide.offset = commit && !reduceMotion ? -CGFloat(slide.direction) : 0
        } completion: {
            guard slide.neighbor === page else { return }
            if commit { state.showPage(page) }
            reset()
        }
    }
}
