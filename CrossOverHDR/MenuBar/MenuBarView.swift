import SwiftUI
import ScreenCaptureKit

protocol MenuBarViewDelegate: AnyObject {
    func didToggleHDR(enabled: Bool)
    func didSelectWindow(_ window: SCWindow)
}

struct MenuBarView: View {
    @ObservedObject var settings: SettingsModel
    weak var delegate: MenuBarViewDelegate?

    @State private var availableWindows: [SCWindow] = []
    @State private var isLoadingWindows = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {

            // Header
            HStack {
                Image(systemName: "sun.max.trianglebadge.exclamationmark")
                    .foregroundColor(.accentColor)
                    .font(.title2)
                Text("CrossOver HDR")
                    .font(.headline)
                Spacer()
            }
            .padding([.horizontal, .top], 16)
            .padding(.bottom, 12)

            Divider()

            // Main Toggle
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("HDR Overlay")
                        .font(.body)
                    Text(settings.isEnabled ? "Active on: \(settings.selectedWindowTitle)" : "Inactive")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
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
            .padding(.vertical, 12)

            Divider()

            // Window Picker
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Target Window")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .textCase(.uppercase)
                    Spacer()
                    Button {
                        refreshWindows()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.secondary)
                }

                if isLoadingWindows {
                    ProgressView()
                        .scaleEffect(0.7)
                        .frame(maxWidth: .infinity)
                } else if availableWindows.isEmpty {
                    Text("No windows found. Launch a CrossOver game first.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(availableWindows, id: \.windowID) { window in
                                WindowRowView(
                                    window: window,
                                    isSelected: window.windowID == settings.selectedWindowID
                                )
                                .onTapGesture {
                                    delegate?.didSelectWindow(window)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: 120)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Divider()

            // Footer Actions
            HStack {
                Button("Advanced Settings…") {
                    openAdvancedSettings()
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundColor(.accentColor)

                Spacer()

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundColor(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .frame(width: 280)
        .onAppear { refreshWindows() }
    }

    private func refreshWindows() {
        isLoadingWindows = true
        Task {
            let content = try? await SCShareableContent.excludingDesktopWindows(
                false,
                onScreenWindowsOnly: true
            )
            await MainActor.run {
                availableWindows = (content?.windows ?? [])
                    .filter { $0.title != nil && !($0.title?.isEmpty ?? true) }
                    .filter { $0.owningApplication?.bundleIdentifier != Bundle.main.bundleIdentifier }
                    .sorted { ($0.title ?? "") < ($1.title ?? "") }
                isLoadingWindows = false
            }
        }
    }

    private func openAdvancedSettings() {
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

struct WindowRowView: View {
    let window: SCWindow
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .foregroundColor(isSelected ? .accentColor : .secondary)
                .font(.caption)
            VStack(alignment: .leading, spacing: 1) {
                Text(window.title ?? "Untitled")
                    .font(.caption)
                    .lineLimit(1)
                if let app = window.owningApplication?.applicationName {
                    Text(app)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
        .cornerRadius(4)
    }
}
