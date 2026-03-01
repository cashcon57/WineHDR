import AppKit
import Metal
import QuartzCore

class OverlayWindowController: NSWindowController {

    private let settings: SettingsModel
    private var metalView: MetalOverlayView!
    private var positionTracker: OverlayPositionTracker?
    private var shaderPipeline: HDRShaderPipeline!
    private var hasReceivedFirstFrame = false
    private var spaceChangeObserver: Any?
    private var screenChangeObserver: Any?
    private var isFullScreenMode = false

    init(settings: SettingsModel) {
        self.settings = settings

        let window = NSWindow(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )

        // CGShieldingWindowLevel: renders above fullscreen apps in their dedicated Space.
        // This is the proven public API for fullscreen overlays (used by BrightIntosh etc.)
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))

        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false

        // Fully mouse-transparent — critical for Wine DXGrab/MouseWarpOverride
        window.ignoresMouseEvents = true
        window.acceptsMouseMovedEvents = false

        // Exclude from ScreenCaptureKit so we don't capture our own overlay
        window.sharingType = .none

        // All spaces, fullscreen-compatible, hidden from Expose/Mission Control
        if #available(macOS 13.0, *) {
            window.collectionBehavior = [
                .canJoinAllSpaces,
                .fullScreenAuxiliary,
                .stationary,
                .ignoresCycle,
                .canJoinAllApplications
            ]
        } else {
            window.collectionBehavior = [
                .canJoinAllSpaces,
                .fullScreenAuxiliary,
                .stationary,
                .ignoresCycle
            ]
        }
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        // Critical: don't hide when app loses focus (always true for fullscreen games)
        window.hidesOnDeactivate = false

        super.init(window: window)

        let device = MTLCreateSystemDefaultDevice()!
        shaderPipeline = HDRShaderPipeline(device: device)

        metalView = MetalOverlayView(frame: .zero, device: device)
        window.contentView = metalView

        setupSpaceChangeObserver()
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit {
        if let obs = spaceChangeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        if let obs = screenChangeObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    /// Re-assert overlay visibility when the user switches Spaces (e.g. entering a fullscreen app)
    private func setupSpaceChangeObserver() {
        spaceChangeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, self.hasReceivedFirstFrame else { return }
            // Re-order the overlay window to ensure it's visible in the new Space
            self.window?.orderFront(nil)

            // In full-screen overlay mode, re-fit to the current screen
            if self.isFullScreenMode, let screen = NSScreen.main {
                self.updateFrame(screen.frame)
            }
        }

        screenChangeObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, self.isFullScreenMode, let screen = NSScreen.main else { return }
            self.updateFrame(screen.frame)
        }
    }

    /// Called every frame from CaptureSession
    func present(texture: MTLTexture, commandBuffer: MTLCommandBuffer) {
        // Show the window on first frame — avoids black flash before capture starts
        if !hasReceivedFirstFrame {
            hasReceivedFirstFrame = true
            DispatchQueue.main.async { [weak self] in
                self?.window?.orderFront(nil)
                print("WineHDR: First frame received — overlay now visible")
            }
        }

        let params = buildParams(texture: texture)

        guard let outputTexture = shaderPipeline.dispatch(
            input: texture,
            commandBuffer: commandBuffer,
            params: params
        ) else { return }

        metalView.present(texture: outputTexture, commandBuffer: commandBuffer)
    }

    private func buildParams(texture: MTLTexture) -> HDRParams {
        settings.frameCounter &+= 1

        var params = HDRParams()
        params.expansionIntensity = settings.expansionIntensity
        params.midtonesThreshold = settings.midtonesThreshold
        params.highlightThreshold = settings.highlightThreshold
        params.edrTargetMultiplier = settings.edrTargetMultiplier
        params.saturationBoost = settings.saturationBoost
        params.preserveShadowDetail = settings.preserveShadowDetail ? 1 : 0
        params.algorithm = Int32(settings.algorithm.shaderIndex)
        params.localSampleRadius = Int32(settings.localSampleRadius)
        params.edrHeadroom = Float(DisplayInfo.currentEDRHeadroom())
        params.textureWidth = UInt32(texture.width)
        params.textureHeight = UInt32(texture.height)
        params.enableDithering = settings.enableDithering ? 1 : 0
        params.frameCounter = settings.frameCounter
        params.ditheringStrength = settings.ditheringStrength
        params.enableDebanding = settings.enableDebanding ? 1 : 0
        params.debandThreshold = settings.debandThreshold
        params.debandRadius = Int32(settings.debandRadius)
        params.debandGrain = settings.debandGrain
        params.enableUIProtection = settings.enableUIProtection ? 1 : 0
        params.uiBrightnessThreshold = settings.uiBrightnessThreshold
        params.uiVarianceThreshold = settings.uiVarianceThreshold
        params.overlayOpacity = settings.overlayOpacity
        return params
    }

    /// Called by OverlayPositionTracker when source window moves/resizes
    func updateFrame(_ frame: CGRect) {
        guard frame.width > 0 && frame.height > 0 else { return }
        window?.setFrame(frame, display: true, animate: false)
        metalView.frame = CGRect(origin: .zero, size: frame.size)

        // Explicitly set drawable to pixel dimensions (Retina-aware)
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        let pixelW = Int(frame.width * scale)
        let pixelH = Int(frame.height * scale)
        guard pixelW > 0 && pixelH > 0 else { return }
        metalView.updateDrawableSize(pixelWidth: pixelW, pixelHeight: pixelH)
    }

    func startTracking(windowID: CGWindowID) {
        positionTracker = OverlayPositionTracker(windowID: windowID) { [weak self] frame in
            DispatchQueue.main.async { self?.updateFrame(frame) }
        }
        positionTracker?.start()
    }

    /// Universal mode: overlay fills the entire screen
    func startFullScreen() {
        isFullScreenMode = true
        positionTracker?.stop()
        positionTracker = nil
        if let screen = NSScreen.main {
            // Order front immediately — window is transparent until frames arrive
            window?.orderFront(nil)
            updateFrame(screen.frame)
        }
    }
}
