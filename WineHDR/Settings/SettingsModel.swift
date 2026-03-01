import Foundation
import Combine
import CoreGraphics

class SettingsModel: ObservableObject {

    static let shared = SettingsModel()

    // MARK: - Simple Mode
    @Published var isEnabled: Bool = false
    @Published var isUniversalMode: Bool = false
    @Published var selectedWindowID: CGWindowID? = nil
    @Published var selectedWindowTitle: String = "No window selected"

    // MARK: - Shader Parameters (Advanced)
    // Defaults tuned for MacBook Pro 16" Liquid Retina XDR (EDR ~3.0-3.2)
    @Published var expansionIntensity: Float = 0.70
    @Published var midtonesThreshold: Float = 0.18   // 18% grey in linear — the photographic standard
    @Published var highlightThreshold: Float = 0.75
    @Published var edrTargetMultiplier: Float = 2.2   // Within sustained 1000-nit range
    @Published var saturationBoost: Float = 0.15      // Hunt effect compensation
    @Published var preserveShadowDetail: Bool = true
    @Published var useLocalLuminance: Bool = false
    @Published var localSampleRadius: Int = 4
    @Published var algorithm: HDRAlgorithm = .pqBoost

    // MARK: - Quality Features
    @Published var enableDithering: Bool = true
    @Published var ditheringStrength: Float = 1.0
    @Published var enableDebanding: Bool = true
    @Published var debandThreshold: Float = 0.03
    @Published var debandRadius: Int = 6
    @Published var debandGrain: Float = 0.015
    @Published var enableUIProtection: Bool = true
    @Published var uiBrightnessThreshold: Float = 0.85
    @Published var uiVarianceThreshold: Float = 0.003

    // MARK: - Display
    @Published var showPerformanceOverlay: Bool = false
    @Published var overlayOpacity: Float = 1.0

    // MARK: - Internal (not persisted)
    var frameCounter: UInt32 = 0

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
        defaults.set(enableDithering, forKey: "enableDithering")
        defaults.set(ditheringStrength, forKey: "ditheringStrength")
        defaults.set(enableDebanding, forKey: "enableDebanding")
        defaults.set(debandThreshold, forKey: "debandThreshold")
        defaults.set(debandRadius, forKey: "debandRadius")
        defaults.set(debandGrain, forKey: "debandGrain")
        defaults.set(enableUIProtection, forKey: "enableUIProtection")
        defaults.set(uiBrightnessThreshold, forKey: "uiBrightnessThreshold")
        defaults.set(uiVarianceThreshold, forKey: "uiVarianceThreshold")
        defaults.set(showPerformanceOverlay, forKey: "showPerformanceOverlay")
        defaults.set(overlayOpacity, forKey: "overlayOpacity")
        defaults.set(isUniversalMode, forKey: "isUniversalMode")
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
        if defaults.object(forKey: "enableDithering") != nil {
            enableDithering = defaults.bool(forKey: "enableDithering")
            ditheringStrength = defaults.float(forKey: "ditheringStrength")
            if ditheringStrength == 0 { ditheringStrength = 1.0 }
        }
        if defaults.object(forKey: "enableDebanding") != nil {
            enableDebanding = defaults.bool(forKey: "enableDebanding")
            debandThreshold = defaults.float(forKey: "debandThreshold")
            debandRadius = defaults.integer(forKey: "debandRadius")
            debandGrain = defaults.float(forKey: "debandGrain")
            if debandThreshold == 0 { debandThreshold = 0.03 }
            if debandRadius == 0 { debandRadius = 6 }
            if debandGrain == 0 { debandGrain = 0.015 }
        }
        if defaults.object(forKey: "enableUIProtection") != nil {
            enableUIProtection = defaults.bool(forKey: "enableUIProtection")
            uiBrightnessThreshold = defaults.float(forKey: "uiBrightnessThreshold")
            uiVarianceThreshold = defaults.float(forKey: "uiVarianceThreshold")
            if uiBrightnessThreshold == 0 { uiBrightnessThreshold = 0.85 }
            if uiVarianceThreshold == 0 { uiVarianceThreshold = 0.003 }
        }
        if defaults.object(forKey: "isUniversalMode") != nil {
            isUniversalMode = defaults.bool(forKey: "isUniversalMode")
        }
    }

    func resetToDefaults() {
        expansionIntensity = 0.70
        midtonesThreshold = 0.18
        highlightThreshold = 0.75
        edrTargetMultiplier = 2.2
        saturationBoost = 0.15
        preserveShadowDetail = true
        useLocalLuminance = false
        localSampleRadius = 4
        algorithm = .pqBoost
        enableDithering = true
        ditheringStrength = 1.0
        enableDebanding = true
        debandThreshold = 0.03
        debandRadius = 6
        debandGrain = 0.015
        enableUIProtection = true
        uiBrightnessThreshold = 0.85
        uiVarianceThreshold = 0.003
        showPerformanceOverlay = false
        overlayOpacity = 1.0
        isUniversalMode = false
    }
}

// MARK: - HDR Algorithm Enum

enum HDRAlgorithm: String, CaseIterable, Identifiable {
    case pqBoost = "pqBoost"
    case parametricRolloff = "parametricRolloff"
    case gammaExpansion = "gammaExpansion"
    case reinhardInverse = "reinhardInverse"
    case localLuminance = "localLuminance"
    case bt2446a = "bt2446a"

    var id: String { rawValue }

    var shaderIndex: Int {
        switch self {
        case .pqBoost: return 5
        case .parametricRolloff: return 0
        case .gammaExpansion: return 1
        case .reinhardInverse: return 2
        case .localLuminance: return 3
        case .bt2446a: return 4
        }
    }

    var displayName: String {
        switch self {
        case .pqBoost: return "PQ Perceptual Boost (Recommended)"
        case .parametricRolloff: return "Parametric Roll-off"
        case .gammaExpansion: return "Gamma Expansion (Fast)"
        case .reinhardInverse: return "Reinhard Inverse (Filmic)"
        case .localLuminance: return "Local Luminance (Context-Aware)"
        case .bt2446a: return "BT.2446-A (ITU Standard)"
        }
    }

    var shortName: String {
        switch self {
        case .pqBoost: return "PQ Boost"
        case .parametricRolloff: return "Parametric"
        case .gammaExpansion: return "Gamma"
        case .reinhardInverse: return "Reinhard"
        case .localLuminance: return "Local Lum"
        case .bt2446a: return "BT.2446-A"
        }
    }

    var description: String {
        switch self {
        case .pqBoost:
            return "Uses the PQ (ST.2084) perceptual quantizer for expansion. Shadows barely change, midtones shift naturally, highlights expand dramatically. The most natural-looking algorithm — based on SpecialK's technique."
        case .parametricRolloff:
            return "Leaves shadows and midtones untouched. Gently lifts upper-mids, aggressively expands specular highlights into XDR headroom. Uses Oklab for hue-preserving saturation."
        case .gammaExpansion:
            return "Simple power curve across the full luminance range. Fastest but can wash out already-bright scenes."
        case .reinhardInverse:
            return "Reverses Reinhard tonemapping before expanding. Best for games with filmic color grading (RPGs, open-world)."
        case .localLuminance:
            return "Samples surrounding pixels for context-aware expansion. Avoids blowing out menus and uniformly bright scenes. Higher GPU cost."
        case .bt2446a:
            return "ITU international standard for SDR-to-HDR. Linear 1:1 below breakpoint, S-curve expansion above. Excellent shadow and highlight handling."
        }
    }
}
