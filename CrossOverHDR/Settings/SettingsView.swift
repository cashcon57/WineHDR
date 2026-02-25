import SwiftUI

struct SettingsView: View {
    @StateObject private var settings = SettingsModel()

    var body: some View {
        TabView {
            ShaderSettingsTab(settings: settings)
                .tabItem { Label("Shader", systemImage: "wand.and.sparkles") }

            DisplaySettingsTab(settings: settings)
                .tabItem { Label("Display", systemImage: "display") }

            AboutTab()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 480, height: 420)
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

            Text("CrossOver HDR")
                .font(.title)
                .fontWeight(.semibold)

            Text("Version 1.0")
                .font(.caption)
                .foregroundColor(.secondary)

            Text("Real-time SDR → HDR luminance expansion for CrossOver, Whisky, and Wine game windows on Apple XDR displays.")
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .padding(.horizontal, 40)

            Spacer()

            Text("Uses ScreenCaptureKit + Metal compute shaders.\nNo hooks, no injection, no private APIs.")
                .font(.caption2)
                .foregroundColor(.tertiary)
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
                .foregroundColor(.tertiary)
        }
    }
}
