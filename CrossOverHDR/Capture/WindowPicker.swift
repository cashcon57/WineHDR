import ScreenCaptureKit

struct WindowPicker {

    static func getWindows() async -> [SCWindow] {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(
            false, onScreenWindowsOnly: true
        ) else { return [] }

        return content.windows
            .filter { $0.title != nil && !($0.title?.isEmpty ?? true) }
            .filter { $0.owningApplication?.bundleIdentifier != Bundle.main.bundleIdentifier }
    }

    static func getWindow(withID id: CGWindowID) async -> SCWindow? {
        let windows = await getWindows()
        return windows.first { $0.windowID == id }
    }
}
