import AppKit
import CoreGraphics

class OverlayPositionTracker {

    private let windowID: CGWindowID
    private let onFrame: (CGRect) -> Void
    private var timer: Timer?

    init(windowID: CGWindowID, onFrame: @escaping (CGRect) -> Void) {
        self.windowID = windowID
        self.onFrame = onFrame
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]]
        guard let windowInfo = info?.first,
              let bounds = windowInfo[kCGWindowBounds as String] as? [String: CGFloat] else { return }

        let screenHeight = NSScreen.main?.frame.height ?? 0
        let x = bounds["X"] ?? 0
        let y = bounds["Y"] ?? 0
        let w = bounds["Width"] ?? 0
        let h = bounds["Height"] ?? 0

        // CGWindowList uses top-left origin; NSWindow uses bottom-left — flip Y
        let frame = CGRect(
            x: x,
            y: screenHeight - y - h,
            width: w,
            height: h
        )
        onFrame(frame)
    }
}
