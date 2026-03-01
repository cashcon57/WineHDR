import AppKit
import SwiftUI
import os.log

private let log = OSLog(subsystem: "com.winehdr.WineHDR", category: "AppDelegate")

class AppDelegate: NSObject, NSApplicationDelegate {

    var statusItem: NSStatusItem!
    var popover: NSPopover?
    var mainPanel: NSPanel?
    var settingsModel = SettingsModel.shared
    var captureSession: CaptureSession?
    var overlayController: OverlayWindowController?
    private var globalHotkey: GlobalHotkey?
    private var eventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        setupGlobalHotkey()
        // Do NOT call CGRequestScreenCaptureAccess() — ScreenCaptureKit handles permission naturally
        showPanel()
        UpdateChecker.checkOnLaunch()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        globalHotkey?.enableGlobalMonitorIfTrusted()
    }

    func applicationWillTerminate(_ notification: Notification) {
        globalHotkey = nil
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    // MARK: - Dock Menu

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Show WineHDR", action: #selector(statusItemClicked), keyEquivalent: ""))
        return menu
    }

    // MARK: - Global Hotkey (Ctrl+Shift+H)

    private func setupGlobalHotkey() {
        globalHotkey = GlobalHotkey(
            keyCode: 0x04, // kVK_ANSI_H
            handler: { [weak self] in
                self?.togglePanel()
            }
        )
    }

    // MARK: - Status Item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.title = "HDR"
            button.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
            button.action = #selector(statusItemClicked)
            button.target = self
            button.toolTip = "WineHDR"
        }
    }

    func updateStatusIcon(active: Bool) {
        if active, let button = statusItem.button {
            let attributed = NSMutableAttributedString(string: "HDR ", attributes: [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold)
            ])
            let dot = NSAttributedString(string: "\u{25CF}", attributes: [
                .font: NSFont.systemFont(ofSize: 6),
                .foregroundColor: NSColor.systemGreen,
                .baselineOffset: 3.0
            ])
            attributed.append(dot)
            button.attributedTitle = attributed
        } else {
            statusItem.button?.title = "HDR"
            statusItem.button?.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        }
    }

    @objc func statusItemClicked() {
        togglePanel()
    }

    // MARK: - Panel / Popover

    private func togglePanel() {
        if let popover = popover, popover.isShown {
            popover.performClose(nil)
            return
        }
        if let panel = mainPanel, panel.isVisible {
            panel.close()
            return
        }
        showPanel()
    }

    private func showPanel() {
        // Try to show as popover from status item (gets liquid glass on Tahoe)
        if let button = statusItem.button, button.window?.isVisible == true {
            showPopover(from: button)
        } else {
            // Fallback: floating panel (when status item is hidden behind notch)
            showFloatingPanel()
        }
    }

    private func showPopover(from button: NSStatusBarButton) {
        if let existing = popover, existing.isShown {
            existing.performClose(nil)
            return
        }

        let pop = NSPopover()
        pop.behavior = .transient
        pop.contentSize = NSSize(width: 300, height: 600)
        let hostingController = NSHostingController(
            rootView: MenuBarView(settings: settingsModel, delegate: self)
        )
        pop.contentViewController = hostingController
        // Activate app first so materials render in their active appearance immediately
        NSApp.activate(ignoringOtherApps: true)
        pop.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover = pop

        // Close popover when clicking outside
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.popover?.performClose(nil)
        }
    }

    private func showFloatingPanel() {
        if let existing = mainPanel, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let panelRect = NSRect(x: 0, y: 0, width: 300, height: 380)
        let panel = NSPanel(
            contentRect: panelRect,
            styleMask: [.titled, .closable, .utilityWindow, .hudWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "WineHDR"
        // Above the HDR overlay (which is at CGShieldingWindowLevel)
        panel.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1)
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        // moveToActiveSpace: follow the user to whichever Space they're on
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]

        let hostingView = NSHostingView(
            rootView: MenuBarView(settings: settingsModel, delegate: self)
        )
        hostingView.frame = panelRect
        hostingView.autoresizingMask = [.width, .height]
        panel.contentView = hostingView

        if let screen = NSScreen.main {
            let screenFrame = screen.visibleFrame
            let x = screenFrame.maxX - 320
            let y = screenFrame.maxY - 400
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        mainPanel = panel
    }
}

// MARK: - Session Management
extension AppDelegate: MenuBarViewDelegate {

    func didToggleHDR(enabled: Bool) {
        if enabled {
            startHDRSession()
        } else {
            stopHDRSession()
        }
        updateStatusIcon(active: enabled)
    }

    func didSelectWindow(id: CGWindowID, title: String) {
        settingsModel.selectedWindowID = id
        settingsModel.selectedWindowTitle = title
        if settingsModel.isEnabled {
            stopHDRSession()
            startHDRSession()
        }
    }

    private func startHDRSession() {
        // ScreenCaptureKit handles permission naturally — if not granted, it will
        // prompt the user or fail gracefully. Do NOT call CGRequestScreenCaptureAccess().
        let mode: CaptureMode
        if settingsModel.isUniversalMode {
            mode = .display
            print("WineHDR: Starting universal (display) capture")
        } else {
            guard let windowID = settingsModel.selectedWindowID else {
                print("WineHDR: No window selected — cannot start window capture")
                return
            }
            mode = .window(windowID)
            print("WineHDR: Starting window capture for ID \(windowID)")
        }

        let overlay = OverlayWindowController(settings: settingsModel)
        if settingsModel.isUniversalMode {
            overlay.startFullScreen()
        } else if let windowID = settingsModel.selectedWindowID {
            overlay.startTracking(windowID: windowID)
        }
        overlayController = overlay

        let session = CaptureSession(mode: mode, settings: settingsModel)
        session.frameHandler = { [weak overlay] texture, commandBuffer in
            overlay?.present(texture: texture, commandBuffer: commandBuffer)
        }
        // Auto-restart capture if the stream stops unexpectedly (e.g. fullscreen transition)
        session.onStreamStopped = { [weak self] in
            guard let self = self, self.settingsModel.isEnabled else { return }
            print("WineHDR: Auto-restarting capture after unexpected stream stop")
            self.stopHDRSession()
            // Brief delay to let the fullscreen transition settle
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self = self, self.settingsModel.isEnabled else { return }
                self.startHDRSession()
            }
        }
        session.start()
        captureSession = session
    }

    private func stopHDRSession() {
        captureSession?.stop()
        captureSession = nil
        overlayController?.close()
        overlayController = nil
    }

    private func showPermissionAlert() {
        let alert = NSAlert()
        alert.messageText = "Screen Recording Permission Required"
        alert.informativeText = "WineHDR needs Screen Recording access to capture and enhance game windows.\n\nGo to System Settings > Privacy & Security > Screen Recording and enable WineHDR."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                NSWorkspace.shared.open(url)
            }
        }
    }
}
