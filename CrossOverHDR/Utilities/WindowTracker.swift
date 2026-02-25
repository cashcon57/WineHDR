import AppKit
import CoreGraphics

/// WindowTracker provides utilities for querying window positions via the
/// CGWindowList API. The main position-tracking logic lives in
/// OverlayPositionTracker, which polls the target window at 60Hz.
///
/// This file provides supplementary utilities for window discovery and
/// coordinate conversion.

struct WindowTracker {

    /// Returns the screen-space frame of a window by its CGWindowID.
    /// Returns nil if the window no longer exists.
    static func frame(for windowID: CGWindowID) -> CGRect? {
        let info = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]]
        guard let windowInfo = info?.first,
              let bounds = windowInfo[kCGWindowBounds as String] as? [String: CGFloat] else { return nil }

        let x = bounds["X"] ?? 0
        let y = bounds["Y"] ?? 0
        let w = bounds["Width"] ?? 0
        let h = bounds["Height"] ?? 0

        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// Converts a CGWindowList top-left-origin frame to NSWindow bottom-left-origin frame.
    static func convertToNSWindowFrame(_ cgFrame: CGRect) -> CGRect {
        let screenHeight = NSScreen.main?.frame.height ?? 0
        return CGRect(
            x: cgFrame.origin.x,
            y: screenHeight - cgFrame.origin.y - cgFrame.height,
            width: cgFrame.width,
            height: cgFrame.height
        )
    }

    /// Returns true if the window with the given ID still exists on screen.
    static func windowExists(_ windowID: CGWindowID) -> Bool {
        return frame(for: windowID) != nil
    }
}
