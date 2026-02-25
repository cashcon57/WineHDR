import AppKit
import SwiftUI
import ScreenCaptureKit

class AppDelegate: NSObject, NSApplicationDelegate {

    var statusItem: NSStatusItem!
    var popover: NSPopover!
    var settingsModel = SettingsModel()
    var captureSession: CaptureSession?
    var overlayController: OverlayWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        setupPopover()
        requestScreenCapturePermission()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "sun.max.trianglebadge.exclamationmark", accessibilityDescription: "CrossOver HDR")
            button.action = #selector(togglePopover)
            button.target = self
        }
    }

    private func setupPopover() {
        popover = NSPopover()
        popover.contentSize = NSSize(width: 280, height: 320)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(
            rootView: MenuBarView(settings: settingsModel, delegate: self)
        )
    }

    @objc func togglePopover() {
        if let button = statusItem.button {
            if popover.isShown {
                popover.performClose(nil)
            } else {
                popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
                popover.contentViewController?.view.window?.makeKeyAndOrderFront(nil)
            }
        }
    }

    func requestScreenCapturePermission() {
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { _, _ in }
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
        let iconName = enabled ? "sun.max.trianglebadge.exclamationmark.fill" : "sun.max.trianglebadge.exclamationmark"
        statusItem.button?.image = NSImage(systemSymbolName: iconName, accessibilityDescription: nil)
    }

    func didSelectWindow(_ window: SCWindow) {
        settingsModel.selectedWindowID = window.windowID
        settingsModel.selectedWindowTitle = window.title ?? "Unknown Window"
        if settingsModel.isEnabled {
            stopHDRSession()
            startHDRSession()
        }
    }

    private func startHDRSession() {
        guard let windowID = settingsModel.selectedWindowID else { return }
        let session = CaptureSession(windowID: windowID, settings: settingsModel)
        let overlay = OverlayWindowController(settings: settingsModel)
        session.frameHandler = { [weak overlay] texture, commandBuffer in
            overlay?.present(texture: texture, commandBuffer: commandBuffer)
        }
        session.start()
        captureSession = session
        overlayController = overlay
        overlay.showWindow(nil)
        overlay.startTracking(windowID: windowID)
    }

    private func stopHDRSession() {
        captureSession?.stop()
        captureSession = nil
        overlayController?.close()
        overlayController = nil
    }
}
