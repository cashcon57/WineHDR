import ScreenCaptureKit
import Metal
import CoreMedia

class CaptureSession: NSObject {

    /// Called on every captured frame with a Metal texture ready for the shader
    var frameHandler: ((MTLTexture, MTLCommandBuffer) -> Void)?

    private let windowID: CGWindowID
    private let settings: SettingsModel
    private var stream: SCStream?
    private var filter: SCContentFilter?
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let textureCache: CVMetalTextureCache

    /// Performance tracking
    private var lastFrameTime: CFTimeInterval = 0
    var currentFrameTime: Double = 0 // milliseconds

    init(windowID: CGWindowID, settings: SettingsModel) {
        self.windowID = windowID
        self.settings = settings
        self.device = MTLCreateSystemDefaultDevice()!
        self.commandQueue = device.makeCommandQueue()!

        var cache: CVMetalTextureCache!
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        self.textureCache = cache

        super.init()
    }

    func start() {
        Task {
            guard let window = await WindowPicker.getWindow(withID: windowID) else {
                print("CrossOver HDR: Could not find window with ID \(windowID)")
                return
            }

            let filter = SCContentFilter(desktopIndependentWindow: window)
            self.filter = filter

            let config = SCStreamConfiguration()
            config.scalesToFit = false
            config.pixelFormat = kCVPixelFormatType_64RGBAHalf
            config.colorSpaceName = CGColorSpace.extendedLinearDisplayP3 as CFString
            config.capturesAudio = false
            config.showsCursor = false
            config.minimumFrameInterval = CMTime(value: 1, timescale: 120)

            let stream = SCStream(filter: filter, configuration: config, delegate: nil)
            try? stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .global(qos: .userInteractive))
            try? await stream.startCapture()
            self.stream = stream
        }
    }

    func stop() {
        Task {
            try? await stream?.stopCapture()
            stream = nil
        }
    }

    func updateWindow(windowID: CGWindowID) {
        stop()
    }
}

// MARK: - SCStreamOutput
extension CaptureSession: SCStreamOutput {

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let start = CACurrentMediaTime()

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)

        var cvTexture: CVMetalTexture?
        let result = CVMetalTextureCacheCreateTextureFromImage(
            nil,
            textureCache,
            pixelBuffer,
            nil,
            .rgba16Float,
            width,
            height,
            0,
            &cvTexture
        )

        guard result == kCVReturnSuccess, let cvTex = cvTexture,
              let inputTexture = CVMetalTextureGetTexture(cvTex) else { return }

        guard let commandBuffer = commandQueue.makeCommandBuffer() else { return }
        commandBuffer.label = "CrossOverHDR Frame"

        frameHandler?(inputTexture, commandBuffer)

        currentFrameTime = (CACurrentMediaTime() - start) * 1000
    }
}
