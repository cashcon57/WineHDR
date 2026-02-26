import AppKit
import ScreenCaptureKit
import CoreGraphics

struct WindowInfo {
    let windowID: CGWindowID
    let title: String
    let appName: String
    let bundleID: String
    let frame: CGRect
}

struct WindowPicker {

    /// Check if Screen Recording permission is granted
    static var hasScreenRecordingPermission: Bool {
        return CGPreflightScreenCaptureAccess()
    }

    /// Request Screen Recording permission (opens System Settings on first call)
    static func requestScreenRecordingPermission() -> Bool {
        return CGRequestScreenCaptureAccess()
    }

    /// List windows using CGWindowList
    /// With Screen Recording permission: sees all window names
    /// Without: window names from other apps may be nil
    static func listWindows() -> [WindowInfo] {
        guard let windowList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else { return [] }

        let ownBundleID = Bundle.main.bundleIdentifier ?? ""
        let ownPID = ProcessInfo.processInfo.processIdentifier

        return windowList.compactMap { info in
            guard let windowID = info[kCGWindowNumber as String] as? CGWindowID,
                  let ownerPID = info[kCGWindowOwnerPID as String] as? Int32 else { return nil }

            // Skip our own process
            if ownerPID == ownPID { return nil }

            let title = info[kCGWindowName as String] as? String
            let appName = info[kCGWindowOwnerName as String] as? String ?? ""
            let layer = info[kCGWindowLayer as String] as? Int ?? 0

            // Get bundle ID from PID
            let app = NSRunningApplication(processIdentifier: ownerPID)
            let bundleID = app?.bundleIdentifier ?? ""

            // Skip our own app by bundle ID too
            if bundleID == ownBundleID { return nil }

            // Skip menu bar items, system UI, and other non-content windows
            // Layer 0 = normal windows, layer 25 = desktop, negative = below desktop
            if layer != 0 { return nil }

            // Get window bounds
            var frame = CGRect.zero
            if let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
               let x = boundsDict["X"] as? CGFloat,
               let y = boundsDict["Y"] as? CGFloat,
               let w = boundsDict["Width"] as? CGFloat,
               let h = boundsDict["Height"] as? CGFloat {
                frame = CGRect(x: x, y: y, width: w, height: h)
            }

            // Skip tiny windows (less than 100x100 — not game/app content)
            if frame.width < 100 || frame.height < 100 { return nil }

            // Known Wine/game translation layer process names
            let lowerAppName = appName.lowercased()
            let lowerBundleID = bundleID.lowercased()
            let isWineApp = lowerAppName.contains("wine") ||
                            lowerAppName.contains("crossover") ||
                            lowerAppName.contains("gptk") ||
                            lowerAppName.contains("game porting") ||
                            lowerAppName.contains("whisky") ||
                            lowerAppName.contains("d3dmetal") ||
                            lowerBundleID.contains("wine") ||
                            lowerBundleID.contains("crossover") ||
                            lowerBundleID.contains("whisky") ||
                            lowerBundleID.contains("gcenx") ||
                            lowerBundleID.contains("gptk")

            let hasTitle = title != nil && !(title?.isEmpty ?? true)

            // Include if:
            // 1. Window has a title (normal app), OR
            // 2. It's a Wine/CrossOver/GPTK/Whisky process, OR
            // 3. It's a reasonably large window (likely a game) even without a title
            let isLargeWindow = frame.width >= 640 && frame.height >= 480
            guard hasTitle || isWineApp || isLargeWindow else { return nil }

            // Build a useful display title
            let displayTitle: String
            if let t = title, !t.isEmpty {
                displayTitle = t
            } else if isWineApp {
                displayTitle = "\(appName) Window"
            } else {
                displayTitle = "Untitled (\(Int(frame.width))x\(Int(frame.height)))"
            }

            return WindowInfo(
                windowID: windowID,
                title: displayTitle,
                appName: appName,
                bundleID: bundleID,
                frame: frame
            )
        }
    }

    /// Get an SCWindow by ID — only called when starting capture (requires permission)
    static func getWindow(withID id: CGWindowID) async -> SCWindow? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: false
        ) else { return nil }
        return content.windows.first { $0.windowID == id }
    }
}
