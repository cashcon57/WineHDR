import ScreenCaptureKit
import Metal
import CoreMedia

/// Capture mode: single window or full display
enum CaptureMode {
    case window(CGWindowID)
    case display
}

class CaptureSession: NSObject {

    /// Called on every captured frame with a Metal texture ready for the shader
    var frameHandler: ((MTLTexture, MTLCommandBuffer) -> Void)?

    /// Called when the stream stops unexpectedly (e.g. fullscreen transition)
    var onStreamStopped: (() -> Void)?

    private let mode: CaptureMode
    private let settings: SettingsModel
    private var stream: SCStream?
    private var filter: SCContentFilter?
    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let textureCache: CVMetalTextureCache
    private var isStopping = false

    /// Performance tracking
    private var lastFrameTime: CFTimeInterval = 0
    var currentFrameTime: Double = 0 // milliseconds
    private var frameCount: Int = 0

    init(mode: CaptureMode, settings: SettingsModel) {
        self.mode = mode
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
            do {
                let filter: SCContentFilter
                var capturePixelWidth = 0
                var capturePixelHeight = 0

                switch mode {
                case .window(let windowID):
                    guard let window = await WindowPicker.getWindow(withID: windowID) else {
                        print("WineHDR: Could not find window with ID \(windowID)")
                        return
                    }
                    filter = SCContentFilter(desktopIndependentWindow: window)
                    // Window capture: use window frame * scale for pixel dimensions
                    let scale = await MainActor.run { NSScreen.main?.backingScaleFactor ?? 2.0 }
                    capturePixelWidth = Int(CGFloat(window.frame.width) * scale)
                    capturePixelHeight = Int(CGFloat(window.frame.height) * scale)
                    print("WineHDR: Starting window capture for '\(window.title ?? "untitled")' (\(windowID)) at \(capturePixelWidth)x\(capturePixelHeight) pixels")

                case .display:
                    let content = try await SCShareableContent.excludingDesktopWindows(
                        false, onScreenWindowsOnly: true
                    )
                    guard let display = content.displays.first else {
                        print("WineHDR: No displays found")
                        return
                    }
                    // Exclude our own app from the capture to prevent feedback loops
                    let ownApp = content.applications.first {
                        $0.bundleIdentifier == Bundle.main.bundleIdentifier
                    }
                    let excludedApps = ownApp.map { [$0] } ?? []
                    filter = SCContentFilter(display: display, excludingApplications: excludedApps, exceptingWindows: [])
                    // Display capture: use NSScreen pixel dimensions (not SCDisplay which may be points)
                    let screenInfo = await MainActor.run { () -> (CGFloat, CGFloat, CGFloat) in
                        let screen = NSScreen.main ?? NSScreen.screens[0]
                        return (screen.frame.width, screen.frame.height, screen.backingScaleFactor)
                    }
                    capturePixelWidth = Int(screenInfo.0 * screenInfo.2)
                    capturePixelHeight = Int(screenInfo.1 * screenInfo.2)
                    print("WineHDR: Starting display capture — SCDisplay: \(display.width)x\(display.height), capture output: \(capturePixelWidth)x\(capturePixelHeight) pixels (scale: \(screenInfo.2)x)")
                }

                self.filter = filter

                let config = SCStreamConfiguration()
                config.pixelFormat = kCVPixelFormatType_64RGBAHalf
                config.colorSpaceName = CGColorSpace.extendedLinearDisplayP3 as CFString
                config.capturesAudio = false
                config.showsCursor = false
                config.minimumFrameInterval = CMTime(value: 1, timescale: 120)
                config.queueDepth = 3

                // Set capture dimensions
                switch mode {
                case .window:
                    // Window mode: let ScreenCaptureKit use the window's native pixel resolution
                    // Don't set explicit dimensions — avoids scaling artifacts
                    config.scalesToFit = false
                case .display:
                    // Display mode: explicitly set pixel dimensions to prevent point/pixel mismatch
                    config.width = capturePixelWidth
                    config.height = capturePixelHeight
                    config.scalesToFit = true
                }

                let stream = SCStream(filter: filter, configuration: config, delegate: self)
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .global(qos: .userInteractive))
                try await stream.startCapture()
                self.stream = stream
                print("WineHDR: Capture started successfully (mode: \(mode))")
            } catch {
                print("WineHDR: Capture FAILED — \(error)")
                print("WineHDR: Error description: \(error.localizedDescription)")
                if let scError = error as? SCStreamError {
                    print("WineHDR: SCStreamError code: \(scError.code)")
                }
            }
        }
    }

    func stop() {
        isStopping = true
        Task {
            try? await stream?.stopCapture()
            stream = nil
            print("WineHDR: Capture stopped (delivered \(frameCount) frames)")
        }
    }
}

// MARK: - SCStreamDelegate (error handling)
extension CaptureSession: SCStreamDelegate {

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        print("WineHDR: Stream stopped with error — \(error)")
        print("WineHDR: Error description: \(error.localizedDescription)")

        // If we didn't initiate the stop, notify the delegate so it can restart
        if !isStopping {
            print("WineHDR: Unexpected stream stop — notifying for restart")
            DispatchQueue.main.async { [weak self] in
                self?.onStreamStopped?()
            }
        }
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
        commandBuffer.label = "WineHDR Frame"

        // Keep the CVMetalTexture alive until the GPU finishes reading
        commandBuffer.addCompletedHandler { _ in
            _ = cvTex
        }

        frameHandler?(inputTexture, commandBuffer)

        frameCount += 1
        currentFrameTime = (CACurrentMediaTime() - start) * 1000

        if frameCount == 1 || frameCount == 10 {
            print("WineHDR: Frame #\(frameCount) — capture texture: \(width)x\(height), frame time: \(String(format: "%.1f", currentFrameTime))ms")
        }
    }
}
