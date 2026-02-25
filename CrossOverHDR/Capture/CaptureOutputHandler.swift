// CaptureOutputHandler.swift
// CrossOverHDR
//
// This is intentionally thin. The frameHandler closure in CaptureSession
// bridges directly to OverlayWindowController.present(texture:commandBuffer:).
// No additional coordinator class is needed unless multi-window support is added in v2.
