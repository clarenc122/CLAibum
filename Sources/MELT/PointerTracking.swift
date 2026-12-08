import SwiftUI
import AppKit

/// Tracks only this app's panel. It does not intercept clicks or observe other apps.
struct PointerTracking: NSViewRepresentable {
    var moved: (CGPoint?) -> Void
    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView(); view.moved = moved; return view
    }
    func updateNSView(_ view: TrackingView, context: Context) { view.moved = moved }
    static func dismantleNSView(_ view: TrackingView, coordinator: ()) { view.stop() }

    final class TrackingView: NSView {
        var moved: ((CGPoint?) -> Void)?
        private var area: NSTrackingArea?
        private var monitor: Any?
        private var inside = false
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow(); stop()
            guard window != nil else { return }
            window?.acceptsMouseMovedEvents = true
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .leftMouseDown]) { [weak self] event in
                self?.sample(event)
                return event
            }
            updateTrackingAreas()
        }
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let area { removeTrackingArea(area) }
            let tracking = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect, .enabledDuringMouseDrag], owner: self)
            addTrackingArea(tracking); area = tracking
        }
        override func mouseEntered(with event: NSEvent) { sample(event) }
        override func mouseMoved(with event: NSEvent) { sample(event) }
        override func mouseExited(with event: NSEvent) { inside = false; moved?(nil) }
        private func sample(_ event: NSEvent) {
            guard let window, event.window === window else { return }
            let point = convert(event.locationInWindow, from: nil)
            if bounds.contains(point) { inside = true; moved?(point) }
            else if inside { inside = false; moved?(nil) }
        }
        func stop() { if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil } }
    }
}

/// Local horizontal scroll input; leaves clicks and vertical scrolling to AppKit.
struct CoverFlowScrollInput: NSViewRepresentable {
    var changed: (Double) -> Void
    var ended: () -> Void
    func makeNSView(context: Context) -> ScrollView { let view = ScrollView(); view.changed = changed; view.ended = ended; return view }
    func updateNSView(_ view: ScrollView, context: Context) { view.changed = changed; view.ended = ended }
    static func dismantleNSView(_ view: ScrollView, coordinator: ()) { view.stop() }
    final class ScrollView: NSView {
        var changed: ((Double) -> Void)?
        var ended: (() -> Void)?
        private var monitor: Any?
        private var finish: DispatchWorkItem?
        private var active = false
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow(); stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self, let window = self.window, event.window === window,
                      self.bounds.contains(self.convert(event.locationInWindow, from: nil)) else { return event }
                if event.phase.contains(.began) { self.active = false }
                let horizontal = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
                guard self.active || horizontal else { return event }
                self.active = true
                self.finish?.cancel()
                self.changed?(Double(event.scrollingDeltaX) * (event.hasPreciseScrollingDeltas ? 1 : 12))
                let work = DispatchWorkItem { [weak self] in
                    guard let self else { return }; self.active = false; self.ended?()
                }
                self.finish = work
                // A short grace period lets native momentum arrive before snapping.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: work)
                return nil
            }
        }
        func stop() {
            finish?.cancel(); finish = nil; active = false
            if let monitor { NSEvent.removeMonitor(monitor); self.monitor = nil }
        }
    }
}
