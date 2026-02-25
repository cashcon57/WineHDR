import AppKit

struct DisplayInfo {

    /// Returns the current EDR headroom of the main display.
    /// On a MacBook Pro XDR at typical brightness: ~3.0–3.2
    /// On a non-HDR display: 1.0 (no headroom)
    static func currentEDRHeadroom() -> CGFloat {
        return NSScreen.main?.maximumExtendedDynamicRangeColorComponentValue ?? 1.0
    }

    /// Returns whether the current display supports EDR at all
    static var supportsEDR: Bool {
        return currentEDRHeadroom() > 1.0
    }

    /// Returns display peak luminance in nits (approximate)
    /// XDR headroom 3.2 × reference white ~500 nits = ~1600 nits
    static var peakNits: CGFloat {
        return currentEDRHeadroom() * 500
    }
}
