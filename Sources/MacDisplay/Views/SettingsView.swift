import SwiftUI

struct SettingsView: View {
    @Bindable var controller: AppController

    var body: some View {
        NavigationSplitView {
            List(selection: Binding<SettingsTab?>(
                get: { controller.selectedSettingsTab },
                set: { if let tab = $0 { controller.selectedSettingsTab = tab } }
            )) {
                Section {
                    HStack(spacing: 9) {
                        AppIconBadgeView(size: 26)
                        Text("MacDisplay")
                            .font(.system(size: 13.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    Label("Displays", systemImage: "display")
                        .badge(controller.displays.count)
                        .tag(SettingsTab.displays)

                    Label("Custom HiDPI", systemImage: "sparkles.rectangle.stack")
                        .tag(SettingsTab.customHiDPI)

                    Label("Shortcuts", systemImage: "keyboard")
                        .tag(SettingsTab.shortcuts)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 180, ideal: 196, max: 220)
        } detail: {
            ZStack(alignment: .bottom) {
                Group {
                    switch controller.selectedSettingsTab {
                    case .displays:
                        DisplaysSettingsTab(controller: controller)
                    case .customHiDPI:
                        CustomHiDPITab(controller: controller)
                    case .shortcuts:
                        ShortcutsSettingsTab(controller: controller)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let error = controller.lastErrorMessage {
                    toastBanner(text: error, isError: true) {
                        controller.lastErrorMessage = nil
                    }
                    .padding(.bottom, 16)
                    .padding(.horizontal, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else if let status = controller.lastStatusMessage {
                    toastBanner(text: status, isError: false) {
                        controller.lastStatusMessage = nil
                    }
                    .padding(.bottom, 16)
                    .padding(.horizontal, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle(detailTitle)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        controller.refreshDisplays()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .help("Refresh Displays")
                }

                ToolbarItem(placement: .primaryAction) {
                    Button {
                        controller.enableAllDisplays()
                    } label: {
                        Label("All On", systemImage: "display.2")
                    }
                    .disabled(!controller.canTogglePower)
                    .help("Re-enable All Displays")
                }
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.85), value: controller.lastStatusMessage)
            .animation(.spring(response: 0.28, dampingFraction: 0.85), value: controller.lastErrorMessage)
        }
        .frame(minWidth: 700, minHeight: 500)
    }

    private var detailTitle: String {
        switch controller.selectedSettingsTab {
        case .displays: return "Displays"
        case .customHiDPI: return "Custom HiDPI"
        case .shortcuts: return "Shortcuts"
        }
    }

    private func toastBanner(text: String, isError: Bool, onDismiss: @escaping () -> Void) -> some View {
        let color: Color = isError ? .red : .green
        return HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isError ? .red : .primary)
                .lineLimit(2)
            Spacer(minLength: 8)
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlassCapsule(tint: color.opacity(0.22))
    }
}
