import Metal

class HDRShaderPipeline {

    private let device: MTLDevice
    private var computePipeline: MTLComputePipelineState!
    private var outputTexture: MTLTexture?

    init(device: MTLDevice) {
        self.device = device
        buildPipeline()
    }

    private func buildPipeline() {
        let library = device.makeDefaultLibrary()!
        let function = library.makeFunction(name: "hdrExpand")!
        computePipeline = try! device.makeComputePipelineState(function: function)
    }

    func dispatch(input: MTLTexture, commandBuffer: MTLCommandBuffer, params: HDRParams) -> MTLTexture? {
        // Lazily allocate or resize output texture
        if outputTexture?.width != input.width || outputTexture?.height != input.height {
            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba16Float,
                width: input.width,
                height: input.height,
                mipmapped: false
            )
            desc.usage = [.shaderRead, .shaderWrite]
            desc.storageMode = .private
            outputTexture = device.makeTexture(descriptor: desc)
        }

        guard let output = outputTexture else { return nil }

        var mutableParams = params
        let paramsBuffer = device.makeBuffer(
            bytes: &mutableParams,
            length: MemoryLayout<HDRParams>.stride,
            options: .storageModeShared
        )!

        let encoder = commandBuffer.makeComputeCommandEncoder()!
        encoder.setComputePipelineState(computePipeline)
        encoder.setTexture(input, index: 0)
        encoder.setTexture(output, index: 1)
        encoder.setTexture(input, index: 2)  // Same texture for local sampling
        encoder.setBuffer(paramsBuffer, offset: 0, index: 0)

        let threadgroupSize = MTLSize(width: 16, height: 16, depth: 1)
        let threadgroupCount = MTLSize(
            width: (input.width + 15) / 16,
            height: (input.height + 15) / 16,
            depth: 1
        )
        encoder.dispatchThreadgroups(threadgroupCount, threadsPerThreadgroup: threadgroupSize)
        encoder.endEncoding()

        return output
    }
}
