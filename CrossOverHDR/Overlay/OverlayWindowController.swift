import AppKit
import Metal
import QuartzCore

class OverlayWindowController: NSWindowController {

    private let settings: SettingsModel
    private var metalView: MetalOverlayView!
    private var positionTracker: OverlayPositionTracker?
    private var shaderPipeline: HDRShaderPipeline!

    init(settings: SettingsModel) {
        self.settings = settings

        let window = NSWindow(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = .floating
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window.isReleasedWhenClosed = false

        super.init(window: window)

        let device = MTLCreateSystemDefaultDevice()!
        shaderPipeline = HDRShaderPipeline(device: device)

        metalView = MetalOverlayView(frame: .zero, device: device)
        window.contentView = metalView
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Called every frame from CaptureSession
    func present(texture: MTLTexture, commandBuffer: MTLCommandBuffer) {
        let params = buildParams(texture: texture)

        guard let outputTexture = shaderPipeline.dispatch(
            input: texture,
            commandBuffer: commandBuffer,
            params: params
        ) else { return }

        metalView.present(texture: outputTexture, commandBuffer: commandBuffer)
    }

    private func buildParams(texture: MTLTexture) -> HDRParams {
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
        return params
    }

    /// Called by OverlayPositionTracker when source window moves/resizes
    func updateFrame(_ frame: CGRect) {
        window?.setFrame(frame, display: true, animate: false)
        metalView.frame = CGRect(origin: .zero, size: frame.size)
    }

    func startTracking(windowID: CGWindowID) {
        positionTracker = OverlayPositionTracker(windowID: windowID) { [weak self] frame in
            DispatchQueue.main.async { self?.updateFrame(frame) }
        }
        positionTracker?.start()
    }
}
