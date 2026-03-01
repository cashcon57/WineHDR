import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings = SettingsModel.shared

    var body: some View {
        TabView {
            ShaderSettingsTab(settings: settings)
                .tabItem { Label("Shader", systemImage: "wand.and.sparkles") }

            DisplaySettingsTab(settings: settings)
                .tabItem { Label("Display", systemImage: "display") }

            AboutTab()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 480, height: 520)
        .padding()
    }
}

// MARK: - Shader Settings Tab

struct ShaderSettingsTab: View {
    @ObservedObject var settings: SettingsModel

    var body: some View {
        Form {
            Section("Algorithm") {
                Picker("HDR Algorithm", selection: $settings.algorithm) {
                    ForEach(HDRAlgorithm.allCases) { algo in
                        Text(algo.displayName).tag(algo)
                    }
                }
                .pickerStyle(.menu)

                Text(settings.algorithm.description)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Expansion") {
                LabeledSlider(
                    label: "Intensity",
                    value: $settings.expansionIntensity,
                    range: 0...1,
                    hint: "Master strength of HDR expansion. Start here before adjusting other parameters."
                )

                LabeledSlider(
                    label: "Midtones Threshold",
                    value: $settings.midtonesThreshold,
                    range: 0...1,
                    hint: "Luminance below this value is left untouched."
                )

                LabeledSlider(
                    label: "Highlight Threshold",
                    value: $settings.highlightThreshold,
                    range: 0...1,
                    hint: "Luminance above this value receives maximum expansion."
                )

                LabeledSlider(
                    label: "EDR Target Multiplier",
                    value: $settings.edrTargetMultiplier,
                    range: 1.0...3.2,
                    hint: "How far into XDR headroom to push peak highlights. 3.2 = full display brightness."
                )
            }

            Section("Color") {
                LabeledSlider(
                    label: "Saturation Boost",
                    value: $settings.saturationBoost,
                    range: 0...0.5,
                    hint: "Additional P3 wide-color saturation for highlights."
                )

                Toggle("Preserve Shadow Detail", isOn: $settings.preserveShadowDetail)
                    .help("Slightly lifts near-black values to prevent crushed shadows.")
            }

            Section("Local Luminance") {
                Toggle("Enable Local Luminance Sampling", isOn: $settings.useLocalLuminance)
                    .help("Uses neighbourhood pixel sampling for context-aware expansion. High GPU cost.")

                if settings.useLocalLuminance {
                    HStack {
                        Text("Sample Radius")
                        Spacer()
                        Stepper("\(settings.localSampleRadius)px", value: $settings.localSampleRadius, in: 1...8)
                    }
                }
            }

            Section("Debanding") {
                Toggle("Deband Filter", isOn: $settings.enableDebanding)
                    .help("Smooths 8-bit quantization staircase gradients before HDR expansion amplifies them. Essential for compressed video (YouTube, in-game cutscenes).")

                if settings.enableDebanding {
                    LabeledSlider(
                        label: "Threshold",
                        value: $settings.debandThreshold,
                        range: 0.005...0.15,
                        hint: "Max luminance difference to treat as same band. Higher = more aggressive smoothing."
                    )

                    HStack {
                        Text("Radius")
                        Spacer()
                        Stepper("\(settings.debandRadius)px", value: $settings.debandRadius, in: 1...16)
                    }
                    Text("How far to sample for band detection. Larger = catches wider bands but costs more.")
                        .font(.caption2)
                        .foregroundColor(.secondary.opacity(0.6))

                    LabeledSlider(
                        label: "Grain",
                        value: $settings.debandGrain,
                        range: 0.0...0.1,
                        hint: "Noise added after debanding to prevent re-quantization. 0 = no grain."
                    )
                }
            }

            Section("Dithering") {
                Toggle("Post-Expansion Dithering", isOn: $settings.enableDithering)
                    .help("Adds noise after HDR expansion to mask residual banding from stretched 8-bit steps.")

                if settings.enableDithering {
                    LabeledSlider(
                        label: "Strength",
                        value: $settings.ditheringStrength,
                        range: 0.5...4.0,
                        hint: "Dithering amplitude multiplier. Higher = more noise, less banding. 1.5 is default."
                    )
                }
            }

            Section("UI Protection") {
                Toggle("UI Protection", isOn: $settings.enableUIProtection)
                    .help("Suppresses HDR expansion on flat bright regions like menus and HUDs.")

                if settings.enableUIProtection {
                    LabeledSlider(
                        label: "UI Brightness Threshold",
                        value: $settings.uiBrightnessThreshold,
                        range: 0.5...1.0,
                        hint: "Pixels above this luminance in flat regions are protected from expansion."
                    )

                    LabeledSlider(
                        label: "UI Variance Threshold",
                        value: $settings.uiVarianceThreshold,
                        range: 0.0...0.02,
                        hint: "Neighbourhood variance below this value = flat region (menu/HUD)."
                    )
                }
            }

            HStack {
                Spacer()
                Button("Reset to Defaults") {
                    settings.resetToDefaults()
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 8)
        }
        .formStyle(.grouped)
    }
}

// MARK: - Display Settings Tab

struct DisplaySettingsTab: View {
    @ObservedObject var settings: SettingsModel

    var body: some View {
        Form {
            Section("Display Info") {
                HStack {
                    Text("EDR Headroom")
                    Spacer()
                    Text(String(format: "%.2fx", DisplayInfo.currentEDRHeadroom()))
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text("Est. Peak Brightness")
                    Spacer()
                    Text(String(format: "%.0f nits", DisplayInfo.peakNits))
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text("EDR Supported")
                    Spacer()
                    Image(systemName: DisplayInfo.supportsEDR ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundColor(DisplayInfo.supportsEDR ? .green : .red)
                }
            }

            Section("Overlay") {
                LabeledSlider(
                    label: "Overlay Opacity",
                    value: $settings.overlayOpacity,
                    range: 0...1,
                    hint: "Blend between original (0) and full HDR (1)."
                )

                Toggle("Show Performance Overlay", isOn: $settings.showPerformanceOverlay)
                    .help("Displays frame time in ms in the overlay corner.")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - About Tab

struct AboutTab: View {
    var body: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "sun.max.trianglebadge.exclamationmark")
                .font(.system(size: 48))
                .foregroundColor(.accentColor)

            Text("WineHDR")
                .font(.title)
                .fontWeight(.semibold)

            Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
                .font(.caption)
                .foregroundColor(.secondary)

            Text("Real-time SDR → HDR luminance expansion for any window on Apple XDR displays.")
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .padding(.horizontal, 40)

            Spacer()

            Text("Uses ScreenCaptureKit + Metal compute shaders.\nNo hooks, no injection, no private APIs.")
                .font(.caption2)
                .foregroundColor(.secondary.opacity(0.6))
                .multilineTextAlignment(.center)

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Labeled Slider Component

struct LabeledSlider: View {
    let label: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let hint: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                Spacer()
                Text(String(format: "%.2f", value))
                    .foregroundColor(.secondary)
                    .monospacedDigit()
                    .font(.caption)
            }
            Slider(value: $value, in: range)
            Text(hint)
                .font(.caption2)
                .foregroundColor(.secondary.opacity(0.6))
        }
    }
}
