import AppKit
import Metal
import QuartzCore

class MetalOverlayView: NSView {

    private let device: MTLDevice
    private var metalLayer: CAMetalLayer!

    init(frame: CGRect, device: MTLDevice) {
        self.device = device
        super.init(frame: frame)
        setupLayer()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupLayer() {
        wantsLayer = true

        metalLayer = CAMetalLayer()
        metalLayer.device = device
        metalLayer.pixelFormat = .rgba16Float
        metalLayer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        metalLayer.wantsExtendedDynamicRangeContent = true
        metalLayer.framebufferOnly = false
        metalLayer.displaySyncEnabled = true
        metalLayer.allowsNextDrawableTimeout = false
        metalLayer.isOpaque = true
        // Default to 2x for Retina
        metalLayer.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0

        layer = metalLayer
    }

    /// Explicitly set the drawable size in pixels (call after window frame changes)
    func updateDrawableSize(pixelWidth: Int, pixelHeight: Int) {
        metalLayer.drawableSize = CGSize(width: pixelWidth, height: pixelHeight)
    }

    private var presentCount = 0

    func present(texture: MTLTexture, commandBuffer: MTLCommandBuffer) {
        guard let drawable = metalLayer.nextDrawable() else { return }

        let copyWidth = min(texture.width, drawable.texture.width)
        let copyHeight = min(texture.height, drawable.texture.height)
        guard copyWidth > 0, copyHeight > 0 else { return }

        presentCount += 1
        if presentCount == 1 {
            print("WineHDR: First present — input: \(texture.width)x\(texture.height), drawable: \(drawable.texture.width)x\(drawable.texture.height), copy: \(copyWidth)x\(copyHeight)")
        }

        let blitEncoder = commandBuffer.makeBlitCommandEncoder()!
        blitEncoder.copy(
            from: texture, sourceSlice: 0, sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: copyWidth, height: copyHeight, depth: 1),
            to: drawable.texture, destinationSlice: 0, destinationLevel: 0,
            destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0)
        )
        blitEncoder.endEncoding()

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    override func layout() {
        super.layout()
        metalLayer.frame = bounds
        // Use window's backing scale factor for accurate Retina pixel dimensions
        let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = CGSize(
            width: bounds.width * scale,
            height: bounds.height * scale
        )
    }
}
