import AppKit
import SwiftUI

class SettingsWindowController: NSWindowController {

    convenience init(settings: SettingsModel) {
        let settingsView = SettingsView()
        let hostingController = NSHostingController(rootView: settingsView)

        let window = NSWindow(contentViewController: hostingController)
        window.title = "CrossOver HDR Settings"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 480, height: 460))
        window.center()

        self.init(window: window)
    }
}
