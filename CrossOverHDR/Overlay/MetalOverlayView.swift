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

        layer = metalLayer
    }

    func present(texture: MTLTexture, commandBuffer: MTLCommandBuffer) {
        guard let drawable = metalLayer.nextDrawable() else { return }

        let blitEncoder = commandBuffer.makeBlitCommandEncoder()!
        blitEncoder.copy(
            from: texture, sourceSlice: 0, sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: texture.width, height: texture.height, depth: 1),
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
        metalLayer.drawableSize = convertToBacking(bounds).size
    }
}
