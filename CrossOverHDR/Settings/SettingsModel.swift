import Foundation
import Combine

class SettingsModel: ObservableObject {

    // MARK: - Simple Mode
    @Published var isEnabled: Bool = false
    @Published var selectedWindowID: CGWindowID? = nil
    @Published var selectedWindowTitle: String = "No window selected"

    // MARK: - Shader Parameters (Advanced)
    @Published var expansionIntensity: Float = 0.75      // 0.0–1.0, master strength
    @Published var midtonesThreshold: Float = 0.60       // Luminance below this: untouched
    @Published var highlightThreshold: Float = 0.85      // Above this: aggressive expansion
    @Published var edrTargetMultiplier: Float = 2.5      // How far into EDR headroom to push peaks (1.0–3.2)
    @Published var saturationBoost: Float = 0.10         // Slight P3 saturation lift (0.0–0.5)
    @Published var preserveShadowDetail: Bool = true     // Lifts near-black floor slightly for shadow visibility
    @Published var useLocalLuminance: Bool = false       // Expensive; use neighbourhood sampling for expansion decisions
    @Published var localSampleRadius: Int = 4            // Pixels; only relevant if useLocalLuminance = true
    @Published var algorithm: HDRAlgorithm = .parametricRolloff

    // MARK: - Display
    @Published var showPerformanceOverlay: Bool = false   // Debug: show ms/frame in corner
    @Published var overlayOpacity: Float = 1.0            // Future: blend between original and HDR

    // MARK: - Persistence
    private let defaults = UserDefaults.standard
    private var cancellables = Set<AnyCancellable>()

    init() {
        load()
        objectWillChange
            .debounce(for: .seconds(0.5), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.save() }
            .store(in: &cancellables)
    }

    func save() {
        defaults.set(expansionIntensity, forKey: "expansionIntensity")
        defaults.set(midtonesThreshold, forKey: "midtonesThreshold")
        defaults.set(highlightThreshold, forKey: "highlightThreshold")
        defaults.set(edrTargetMultiplier, forKey: "edrTargetMultiplier")
        defaults.set(saturationBoost, forKey: "saturationBoost")
        defaults.set(preserveShadowDetail, forKey: "preserveShadowDetail")
        defaults.set(useLocalLuminance, forKey: "useLocalLuminance")
        defaults.set(localSampleRadius, forKey: "localSampleRadius")
        defaults.set(algorithm.rawValue, forKey: "algorithm")
        defaults.set(showPerformanceOverlay, forKey: "showPerformanceOverlay")
        defaults.set(overlayOpacity, forKey: "overlayOpacity")
    }

    func load() {
        if defaults.object(forKey: "expansionIntensity") != nil {
            expansionIntensity = defaults.float(forKey: "expansionIntensity")
            midtonesThreshold = defaults.float(forKey: "midtonesThreshold")
            highlightThreshold = defaults.float(forKey: "highlightThreshold")
            edrTargetMultiplier = defaults.float(forKey: "edrTargetMultiplier")
            saturationBoost = defaults.float(forKey: "saturationBoost")
            preserveShadowDetail = defaults.bool(forKey: "preserveShadowDetail")
            useLocalLuminance = defaults.bool(forKey: "useLocalLuminance")
            localSampleRadius = defaults.integer(forKey: "localSampleRadius")
            algorithm = HDRAlgorithm(rawValue: defaults.string(forKey: "algorithm") ?? "") ?? .parametricRolloff
            showPerformanceOverlay = defaults.bool(forKey: "showPerformanceOverlay")
            overlayOpacity = defaults.float(forKey: "overlayOpacity")
            if overlayOpacity == 0 { overlayOpacity = 1.0 }
        }
    }

    func resetToDefaults() {
        expansionIntensity = 0.75
        midtonesThreshold = 0.60
        highlightThreshold = 0.85
        edrTargetMultiplier = 2.5
        saturationBoost = 0.10
        preserveShadowDetail = true
        useLocalLuminance = false
        localSampleRadius = 4
        algorithm = .parametricRolloff
        showPerformanceOverlay = false
        overlayOpacity = 1.0
    }
}

// MARK: - HDR Algorithm Enum

enum HDRAlgorithm: String, CaseIterable, Identifiable {
    case parametricRolloff = "parametricRolloff"
    case gammaExpansion = "gammaExpansion"
    case reinhardInverse = "reinhardInverse"
    case localLuminance = "localLuminance"

    var id: String { rawValue }

    var shaderIndex: Int {
        switch self {
        case .parametricRolloff: return 0
        case .gammaExpansion: return 1
        case .reinhardInverse: return 2
        case .localLuminance: return 3
        }
    }

    var displayName: String {
        switch self {
        case .parametricRolloff: return "Parametric Roll-off (Recommended)"
        case .gammaExpansion: return "Gamma Expansion (Fast)"
        case .reinhardInverse: return "Reinhard Inverse (Filmic)"
        case .localLuminance: return "Local Luminance (High Quality)"
        }
    }

    var description: String {
        switch self {
        case .parametricRolloff:
            return "Leaves shadows and midtones untouched. Gently lifts upper-mids, aggressively expands specular highlights and emissives into XDR headroom. Best default for most games."
        case .gammaExpansion:
            return "Applies a simple power curve to the entire luminance range. Fastest. Can wash out already-bright scenes."
        case .reinhardInverse:
            return "Assumes the game applied Reinhard tonemapping and attempts to reverse it before expanding. Best for games with filmic looks (RPGs, open-world)."
        case .localLuminance:
            return "Samples surrounding pixels to make context-aware expansion decisions. Avoids blowing out uniformly bright scenes like menus. High GPU cost."
        }
    }
}
