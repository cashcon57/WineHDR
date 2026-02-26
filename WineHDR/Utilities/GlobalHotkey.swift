import AppKit

/// Global hotkey using NSEvent monitors.
/// Uses Accessibility permission for global monitoring (NOT Screen Recording).
final class GlobalHotkey {

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private let keyCode: UInt16
    private let handler: () -> Void

    /// - Parameters:
    ///   - keyCode: Virtual key code (e.g. 0x04 for 'H')
    ///   - handler: Called when Ctrl+Shift+key is pressed
    init(keyCode: UInt16, handler: @escaping () -> Void) {
        self.keyCode = keyCode
        self.handler = handler

        // Global monitor: only register if Accessibility is already granted.
        // This prevents a permission prompt from appearing on every launch.
        // The global hotkey silently becomes available once the user grants
        // Accessibility in System Settings.
        if AXIsProcessTrusted() {
            globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.handleEvent(event)
            }
        }

        // Local monitor: fires when app IS focused (no special permissions)
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if self?.matchesEvent(event) == true {
                self?.handler()
                return nil
            }
            return event
        }
    }

    private func matchesEvent(_ event: NSEvent) -> Bool {
        let eventMods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        return event.keyCode == keyCode && eventMods.contains([.control, .shift])
    }

    /// Re-check Accessibility and register the global monitor if now trusted.
    /// Called periodically or after the user grants Accessibility permission.
    func enableGlobalMonitorIfTrusted() {
        guard globalMonitor == nil, AXIsProcessTrusted() else { return }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleEvent(event)
        }
    }

    private func handleEvent(_ event: NSEvent) {
        if matchesEvent(event) {
            DispatchQueue.main.async { [weak self] in
                self?.handler()
            }
        }
    }

    deinit {
        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
        }
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }
}
