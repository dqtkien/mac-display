import MacDisplayCore
import SwiftUI

struct ShortcutsSettingsTab: View {
    @Bindable var controller: AppController

    private var globalActions: [(title: String, subtitle: String, action: HotKeyAction)] {
        [
            ("Toggle Built-in Display", "Turn MacBook screen off/on when an external display is connected", .toggleBuiltin),
            ("Toggle External Displays", "Turn external monitor(s) off/on (keeps at least 1 active)", .toggleExternal),
            ("Cycle Power Mode", "All On → External Only → Built-in Only", .cyclePowerMode),
            ("Re-enable All Displays", "Emergency rescue shortcut to bring every screen back on", .enableAllDisplays)
        ]
    }

    var body: some View {
        Form {
            Section {
                ForEach(globalActions, id: \.action.storageKey) { item in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.body)
                            Text(item.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        ShortcutRecorderView(
                            combo: Binding(
                                get: { controller.settings.hotKey(for: item.action) },
                                set: { _ in }
                            ),
                            onChanged: { newCombo in
                                controller.updateSettings { $0.setHotKey(newCombo, for: item.action) }
                            }
                        )
                        .frame(width: 136, height: 26)
                    }
                }

                HStack {
                    Text("Press a combo with ⌃, ⌥, or ⌘. Esc cancels, Delete clears.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset Defaults") {
                        controller.resetHotKeysToDefaults()
                    }
                    .controlSize(.small)
                }
            } header: {
                Text("Global Keyboard Shortcuts")
            }

            let physical = controller.displays.filter { !$0.isVirtual }
            if !physical.isEmpty {
                Section("Per-Display Toggle Shortcuts") {
                    ForEach(physical) { display in
                        let action = HotKeyAction.toggleSpecificDisplay(stableKey: display.identity.stableKey)
                        HStack(spacing: 10) {
                            Image(systemName: display.isBuiltin ? "laptopcomputer" : "display")
                                .foregroundStyle(.secondary)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Toggle \(display.name)")
                                    .font(.body)
                                Text(display.isBuiltin ? "Built-in Display" : "External (\(display.identity.vendorHex)/\(display.identity.productHex))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            ShortcutRecorderView(
                                combo: Binding(
                                    get: { controller.settings.hotKey(for: action) },
                                    set: { _ in }
                                ),
                                onChanged: { newCombo in
                                    controller.updateSettings { $0.setHotKey(newCombo, for: action) }
                                }
                            )
                            .frame(width: 136, height: 26)
                        }
                    }
                }
            }

            Section("External Display Automation & Preferences") {
                Picker("When external display connects", selection: Binding(
                    get: { controller.settings.externalConnectAction },
                    set: { action in
                        controller.updateSettings { $0.externalConnectAction = action }
                    }
                )) {
                    ForEach(ExternalConnectAction.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }

                Toggle(isOn: Binding(
                    get: { controller.settings.autoReenableBuiltinOnDisconnect },
                    set: { value in
                        controller.updateSettings { $0.autoReenableBuiltinOnDisconnect = value }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("Auto-restore Built-in Display on disconnect")
                            SubtleTag(text: "Safety Net", tint: .green)
                        }
                        Text("Turns the built-in screen back on when all external displays are unplugged.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(
                    "Auto-apply preferred resolution when a display connects",
                    isOn: Binding(
                        get: { controller.settings.autoApplyPreferredModes },
                        set: { value in
                            controller.updateSettings { $0.autoApplyPreferredModes = value }
                        }
                    )
                )

                Toggle(
                    "Show HUD overlay on shortcut actions",
                    isOn: Binding(
                        get: { controller.settings.showHUDOverlay },
                        set: { value in
                            controller.updateSettings { $0.showHUDOverlay = value }
                        }
                    )
                )

                Toggle(
                    "Confirm resolution changes (15s auto-revert)",
                    isOn: Binding(
                        get: { controller.settings.confirmResolutionChanges },
                        set: { value in
                            controller.updateSettings { $0.confirmResolutionChanges = value }
                        }
                    )
                )

                Toggle(isOn: Binding(
                    get: { controller.launchAtLoginEnabled },
                    set: { controller.setLaunchAtLogin($0) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Launch MacDisplay at Login")
                        if !controller.isRunningFromAppBundle {
                            Text("Run from build/MacDisplay.app to enable Launch at Login.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if controller.launchAtLoginRequiresApproval {
                            HStack(spacing: 6) {
                                Text("Requires approval in System Settings → Login Items.")
                                    .font(.caption)
                                    .foregroundStyle(.orange)
                                Button("Open Login Items…") {
                                    controller.openLoginItemsSettings()
                                }
                                .controlSize(.mini)
                                .buttonStyle(.link)
                            }
                        }
                    }
                }
                .disabled(!controller.isRunningFromAppBundle)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .onAppear {
            controller.refreshLaunchAtLoginStatus()
        }
    }
}
