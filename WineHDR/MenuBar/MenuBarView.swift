import SwiftUI

protocol MenuBarViewDelegate: AnyObject {
    func didToggleHDR(enabled: Bool)
    func didSelectWindow(id: CGWindowID, title: String)
}

struct MenuBarView: View {
    @ObservedObject var settings: SettingsModel
    weak var delegate: MenuBarViewDelegate?

    @State private var availableWindows: [WindowInfo] = []
    @State private var isLoadingWindows = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {

                // Header row — title + toggle
                HStack {
                    Text("HDR")
                        .font(.title3)
                        .fontWeight(.semibold)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { settings.isEnabled },
                        set: { newValue in
                            settings.isEnabled = newValue
                            delegate?.didToggleHDR(enabled: newValue)
                        }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 10)

                Divider().padding(.horizontal, 12)

                // Mode Picker
                Picker("Mode", selection: Binding(
                    get: { settings.isUniversalMode },
                    set: { newValue in
                        settings.isUniversalMode = newValue
                        if settings.isEnabled {
                            delegate?.didToggleHDR(enabled: false)
                            delegate?.didToggleHDR(enabled: true)
                        }
                    }
                )) {
                    Text("Window").tag(false)
                    Text("Universal").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                if settings.isUniversalMode {
                    HStack(spacing: 8) {
                        Image(systemName: "display")
                            .foregroundStyle(.secondary)
                            .font(.body)
                        Text("Entire display")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                } else {
                    windowPickerSection
                }

                // MARK: - Algorithm
                VStack(alignment: .leading, spacing: 4) {
                    sectionHeader("ALGORITHM")
                    Picker("", selection: $settings.algorithm) {
                        ForEach(HDRAlgorithm.allCases) { algo in
                            Text(algo.shortName).tag(algo)
                        }
                    }
                    .pickerStyle(.menu)
                    .padding(.horizontal, 16)
                    Text(settings.algorithm.description)
                        .font(.caption2)
                        .foregroundStyle(.secondary.opacity(0.6))
                        .padding(.horizontal, 16)
                        .padding(.bottom, 6)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 4)
                .glassSectionStyle()
                .padding(.horizontal, 8)
                .padding(.top, 4)

                // MARK: - Expansion
                VStack(alignment: .leading, spacing: 2) {
                    sectionHeader("EXPANSION")
                    compactSlider("Intensity", value: $settings.expansionIntensity, range: 0...1)
                    compactSlider("Midtones", value: $settings.midtonesThreshold, range: 0...1)
                    compactSlider("Highlights", value: $settings.highlightThreshold, range: 0...1)
                    compactSlider("Peak HDR", value: $settings.edrTargetMultiplier, range: 1.0...3.2, format: "%.1f")
                    compactSlider("Saturation", value: $settings.saturationBoost, range: 0...0.5)
                    compactSlider("Opacity", value: $settings.overlayOpacity, range: 0...1)
                    Toggle("Preserve Shadows", isOn: $settings.preserveShadowDetail)
                        .font(.subheadline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 2)
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 4)
                .glassSectionStyle()
                .padding(.horizontal, 8)
                .padding(.top, 4)

                // MARK: - Debanding
                VStack(alignment: .leading, spacing: 2) {
                    sectionHeader("DEBANDING")
                    Toggle("Deband Filter", isOn: $settings.enableDebanding)
                        .font(.subheadline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 2)
                    if settings.enableDebanding {
                        compactSlider("Threshold", value: $settings.debandThreshold, range: 0.005...0.15, format: "%.3f")
                        compactSlider("Grain", value: $settings.debandGrain, range: 0.0...0.1, format: "%.3f")
                        HStack {
                            Text("Radius")
                                .font(.subheadline)
                            Spacer()
                            Stepper("\(settings.debandRadius)px", value: $settings.debandRadius, in: 1...16)
                                .font(.subheadline)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 2)
                    }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 4)
                .glassSectionStyle()
                .padding(.horizontal, 8)
                .padding(.top, 4)
                .animation(.easeInOut(duration: 0.2), value: settings.enableDebanding)

                // MARK: - Dithering
                VStack(alignment: .leading, spacing: 2) {
                    sectionHeader("DITHERING")
                    Toggle("Post-Expansion Dithering", isOn: $settings.enableDithering)
                        .font(.subheadline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 2)
                    if settings.enableDithering {
                        compactSlider("Strength", value: $settings.ditheringStrength, range: 0.5...4.0, format: "%.1f")
                    }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 4)
                .glassSectionStyle()
                .padding(.horizontal, 8)
                .padding(.top, 4)
                .animation(.easeInOut(duration: 0.2), value: settings.enableDithering)

                // MARK: - UI Protection
                VStack(alignment: .leading, spacing: 2) {
                    sectionHeader("UI PROTECTION")
                    Toggle("Protect Bright UI", isOn: $settings.enableUIProtection)
                        .font(.subheadline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 2)
                    if settings.enableUIProtection {
                        compactSlider("Brightness", value: $settings.uiBrightnessThreshold, range: 0.5...1.0)
                        compactSlider("Variance", value: $settings.uiVarianceThreshold, range: 0.0...0.02, format: "%.4f")
                    }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 4)
                .glassSectionStyle()
                .padding(.horizontal, 8)
                .padding(.top, 4)
                .animation(.easeInOut(duration: 0.2), value: settings.enableUIProtection)

                // MARK: - Display Info
                VStack(alignment: .leading, spacing: 2) {
                    sectionHeader("DISPLAY")
                    HStack {
                        Text("EDR Headroom")
                            .font(.subheadline)
                        Spacer()
                        Text(String(format: "%.2fx", DisplayInfo.currentEDRHeadroom()))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 2)
                    HStack {
                        Text("Peak Brightness")
                            .font(.subheadline)
                        Spacer()
                        Text(String(format: "%.0f nits", DisplayInfo.peakNits))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 2)
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 4)
                .glassSectionStyle()
                .padding(.horizontal, 8)
                .padding(.top, 4)

                // Reset button
                HStack {
                    Spacer()
                    Button("Reset to Defaults") {
                        settings.resetToDefaults()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Spacer()
                }
                .padding(.vertical, 10)

            }
        }
        .frame(width: 300)
    }

    // MARK: - Components

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption2)
            .foregroundStyle(.secondary.opacity(0.6))
            .fontWeight(.medium)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 4)
    }

    private func compactSlider(
        _ label: String,
        value: Binding<Float>,
        range: ClosedRange<Float>,
        format: String = "%.2f"
    ) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.subheadline)
                .frame(width: 80, alignment: .leading)
            Slider(value: value, in: range)
            Text(String(format: format, value.wrappedValue))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
    }

    // MARK: - Window Picker

    private var windowPickerSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("TARGET WINDOW")
                    .font(.caption2)
                    .foregroundStyle(Color.secondary.opacity(0.6))
                    .fontWeight(.medium)
                Spacer()
                Button {
                    refreshWindows()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if isLoadingWindows {
                ProgressView()
                    .scaleEffect(0.7)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else if availableWindows.isEmpty {
                Text("Click refresh to list windows")
                    .font(.caption)
                    .foregroundStyle(Color.secondary.opacity(0.6))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } else {
                // Auto-size: show up to 5 windows, scroll if more
                let rowHeight: CGFloat = 36
                let maxVisible = min(availableWindows.count, 5)
                let listHeight = CGFloat(maxVisible) * rowHeight
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(availableWindows, id: \.windowID) { window in
                            WindowRowView(
                                window: window,
                                isSelected: window.windowID == settings.selectedWindowID
                            )
                            .onTapGesture {
                                delegate?.didSelectWindow(id: window.windowID, title: window.title)
                            }
                        }
                    }
                }
                .frame(height: listHeight)
            }
        }
        .padding(.bottom, 6)
    }

    private func refreshWindows() {
        isLoadingWindows = true
        let windows = WindowPicker.listWindows()
        availableWindows = windows.sorted { $0.title < $1.title }
        isLoadingWindows = false
    }
}

struct WindowRowView: View {
    let window: WindowInfo
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.6))
                .font(.subheadline)
            VStack(alignment: .leading, spacing: 1) {
                Text(window.title)
                    .font(.subheadline)
                    .lineLimit(1)
                if !window.appName.isEmpty {
                    Text(window.appName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
        )
        .contentShape(Rectangle())
        .animation(.easeInOut(duration: 0.15), value: isSelected)
    }
}

// MARK: - Liquid Glass Section Background

struct GlassSectionBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        } else {
            content
                .background(
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.primary.opacity(0.04))
                )
        }
    }
}

extension View {
    func glassSectionStyle() -> some View {
        modifier(GlassSectionBackground())
    }
}
