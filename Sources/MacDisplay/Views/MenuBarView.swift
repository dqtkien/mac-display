import AppKit
import MacDisplayCore
import SwiftUI

struct MenuBarView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var controller: AppController
    let openSettings: (SettingsTab, CGDirectDisplayID?) -> Void

    @State private var expandedDisplayID: CGDirectDisplayID?

    private func openSettingsAndDismiss(_ tab: SettingsTab, displayID: CGDirectDisplayID?) {
        dismiss()
        DispatchQueue.main.async {
            openSettings(tab, displayID)
        }
    }

    private var activeCount: Int {
        controller.displays.filter(\.isEnabled).count
    }

    var body: some View {
        VStack(spacing: 10) {
            headerSection

            if controller.hasBuiltinAndExternal {
                Picker("Power Mode", selection: Binding(
                    get: { controller.currentPowerMode },
                    set: { controller.setPowerMode($0) }
                )) {
                    Text("All On").tag(DisplayPowerMode.allOn)
                    Text("External").tag(DisplayPowerMode.externalOnly)
                    Text("Built-in").tag(DisplayPowerMode.builtinOnly)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .disabled(!controller.canTogglePower)
            }

            if let pending = controller.pendingRevert {
                revertBanner(pending)
            }

            if let error = controller.lastErrorMessage {
                statusBanner(text: error, isError: true) {
                    controller.lastErrorMessage = nil
                }
            } else if let status = controller.lastStatusMessage {
                statusBanner(text: status, isError: false) {
                    controller.lastStatusMessage = nil
                }
            }

            displayTilesSection

            Divider()

            footerSection
        }
        .padding(12)
        .frame(width: 356)
        .fixedSize(horizontal: false, vertical: true)
        .background { PopoverSurfaceBackground() }
    }

    @ViewBuilder
    private var displayTilesSection: some View {
        let content = VStack(spacing: 8) {
            if controller.displays.isEmpty {
                ContentUnavailableView(
                    "No Displays Found",
                    systemImage: "display.trianglebadge.exclamationmark",
                    description: Text("Click Refresh to scan connected monitors.")
                )
                .padding(.vertical, 20)
            } else {
                ForEach(controller.displays) { display in
                    DisplayTileView(
                        display: display,
                        modeGroups: controller.groupedModes(for: display.displayID, includeLoDPI: controller.settings.showLoDPIModesInMenu),
                        isExpanded: expandedDisplayID == display.displayID,
                        isTurnOffBlocked: controller.isTurningOffBlocked(for: display),
                        canTogglePower: controller.canTogglePower,
                        showLoDPI: controller.settings.showLoDPIModesInMenu,
                        onToggleExpand: {
                            withAnimation(.snappy(duration: 0.2)) {
                                expandedDisplayID = (expandedDisplayID == display.displayID) ? nil : display.displayID
                            }
                        },
                        onTogglePower: { enabled in
                            controller.setDisplayEnabled(display, enabled: enabled)
                        },
                        onSelectMode: { mode in
                            controller.applyMode(mode, to: display)
                        },
                        onToggleLoDPI: { show in
                            controller.updateSettings { $0.showLoDPIModesInMenu = show }
                        },
                        onSetMain: {
                            controller.setMainDisplay(display)
                        },
                        onUnmirror: {
                            controller.unmirrorDisplay(display)
                        },
                        onOpenCustomHiDPI: {
                            openSettingsAndDismiss(.customHiDPI, displayID: display.displayID)
                        }
                    )
                }
            }
        }

        if controller.displays.count > 4 {
            ScrollView(.vertical, showsIndicators: true) {
                content
            }
            .frame(height: 380)
        } else {
            content
        }
    }

    private var headerSection: some View {
        HStack(spacing: 9) {
            AppIconBadgeView(size: 26)

            VStack(alignment: .leading, spacing: 0.5) {
                Text("MacDisplay")
                    .font(.system(size: 13, weight: .semibold))
                Text("\(activeCount) of \(controller.displays.count) active")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            HStack(spacing: 4) {
                Button {
                    controller.refreshDisplays()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.borderless)
                .help("Refresh Displays")

                Button {
                    openSettingsAndDismiss(.displays, displayID: nil)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.borderless)
                .help("Open Settings")
            }
        }
    }

    private func revertBanner(_ pending: PendingModeRevert) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "timer")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text("Keep \(pending.newMode.displayTitle)?")
                    .font(.system(size: 11.5, weight: .semibold))
                Text("Reverting in \(pending.secondsRemaining)s")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Revert") {
                controller.revertPendingModeChange()
            }
            .controlSize(.small)
            Button("Keep") {
                controller.confirmPendingModeChange()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.12))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.orange.opacity(0.25), lineWidth: 0.5)
                }
        }
    }

    private func statusBanner(text: String, isError: Bool, onDismiss: @escaping () -> Void) -> some View {
        let color: Color = isError ? .red : .green
        return HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(isError ? .red : .primary)
                .lineLimit(2)
            Spacer()
            Button {
                onDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(color.opacity(0.10))
        }
    }

    private var footerSection: some View {
        VStack(spacing: 6) {
            let builtinKey = controller.settings.hotKey(for: .toggleBuiltin)?.displayString ?? "Unset"
            let cycleKey = controller.settings.hotKey(for: .cyclePowerMode)?.displayString ?? "Unset"
            let allOnKey = controller.settings.hotKey(for: .enableAllDisplays)?.displayString ?? "Unset"

            Text("\(builtinKey) Built-in · \(cycleKey) Cycle · \(allOnKey) All On")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            HStack(spacing: 8) {
                Button("Custom HiDPI…") {
                    let target = controller.displays.first(where: { !$0.isBuiltin && !$0.isVirtual })?.displayID
                        ?? controller.displays.first?.displayID
                    openSettingsAndDismiss(.customHiDPI, displayID: target)
                }
                .buttonStyle(.borderless)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.accentColor)

                Spacer()

                Button("Settings…") {
                    openSettingsAndDismiss(.displays, displayID: nil)
                }
                .buttonStyle(.borderless)
                .font(.system(size: 11))

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.borderless)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
        }
    }
}

private struct DisplayTileView: View {
    let display: DisplayInfo
    let modeGroups: [DisplayResolutionGroup]
    let isExpanded: Bool
    let isTurnOffBlocked: Bool
    let canTogglePower: Bool
    let showLoDPI: Bool
    let onToggleExpand: () -> Void
    let onTogglePower: (Bool) -> Void
    let onSelectMode: (DisplayModeInfo) -> Void
    let onToggleLoDPI: (Bool) -> Void
    let onSetMain: () -> Void
    let onUnmirror: () -> Void
    let onOpenCustomHiDPI: () -> Void

    private var iconName: String {
        if display.isVirtual { return "rectangle.dashed" }
        if display.isBuiltin { return "laptopcomputer" }
        return "display"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 9) {
                Image(systemName: iconName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(display.isEnabled ? (display.isVirtual ? .purple : Color.accentColor) : .secondary)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(display.name)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(display.isEnabled ? .primary : .secondary)
                        .lineLimit(1)

                    HStack(spacing: 4) {
                        if !display.isEnabled {
                            SubtleTag(text: "Off", tint: .orange)
                        }
                        if display.isMain {
                            SubtleTag(text: "Main", tint: .blue)
                        }
                        if display.isVirtual {
                            SubtleTag(text: "Virtual", tint: .purple)
                        }
                        if display.isMirrored {
                            SubtleTag(text: "Mirrored", tint: .teal)
                        }
                        if let mode = display.currentMode, display.isEnabled {
                            if mode.isHiDPI {
                                SubtleTag(text: "HiDPI", tint: .green)
                            }
                            if !mode.refreshRateTitle.isEmpty {
                                SubtleTag(text: mode.refreshRateTitle)
                            }
                        }
                        if abs(display.rotation) > 0.5 {
                            SubtleTag(text: "\(Int(display.rotation.rounded()))°")
                        }
                    }
                }

                Spacer(minLength: 4)

                if !display.isVirtual {
                    Toggle("", isOn: Binding(
                        get: { display.isEnabled },
                        set: { onTogglePower($0) }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.mini)
                    .disabled(!canTogglePower || (display.isEnabled && isTurnOffBlocked))
                    .help(isTurnOffBlocked && display.isEnabled ? "At least one physical display must stay active" : "Turn display \(display.isEnabled ? "off" : "on")")
                }
            }

            if display.isEnabled {
                Button(action: onToggleExpand) {
                    HStack(spacing: 6) {
                        if let current = display.currentMode {
                            Text(current.displayTitle)
                                .font(.system(size: 11.5, weight: .medium))
                                .monospacedDigit()
                            Text("(\(current.backingTitle))")
                                .font(.system(size: 10.5))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Select Resolution")
                                .font(.system(size: 11))
                        }
                        Spacer()
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor).opacity(0.65))
                            .overlay {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5)
                            }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if isExpanded {
                    expandedModeList
                }

                HStack(spacing: 10) {
                    Button("Custom HiDPI") {
                        onOpenCustomHiDPI()
                    }
                    .buttonStyle(.borderless)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.accentColor)

                    if !display.isMain && !display.isMirrored {
                        Button("Set Main") {
                            onSetMain()
                        }
                        .buttonStyle(.borderless)
                        .font(.system(size: 10.5))
                    }

                    if display.isMirrored {
                        Button("Unmirror") {
                            onUnmirror()
                        }
                        .buttonStyle(.borderless)
                        .font(.system(size: 10.5))
                    }

                    Spacer()
                }
            }
        }
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.78))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 0.5)
                }
                .shadow(color: .black.opacity(0.05), radius: 2, y: 1)
        }
    }

    private var expandedModeList: some View {
        let groups = modeGroups
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(showLoDPI ? "All Modes" : "HiDPI Modes")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("Filter", selection: Binding(get: { showLoDPI }, set: { onToggleLoDPI($0) })) {
                    Text("HiDPI").tag(false)
                    Text("All").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.mini)
                .frame(width: 96)
            }

            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(spacing: 2) {
                    ForEach(groups) { group in
                        if let primary = group.primaryMode {
                            let isCurrentGroup = display.currentMode.map {
                                $0.logicalWidth == group.logicalWidth
                                    && $0.logicalHeight == group.logicalHeight
                                    && $0.pixelWidth == group.pixelWidth
                                    && $0.pixelHeight == group.pixelHeight
                            } ?? false

                            HStack(spacing: 6) {
                                Button {
                                    onSelectMode(primary)
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 9.5, weight: .bold))
                                            .foregroundStyle(Color.accentColor)
                                            .opacity(isCurrentGroup ? 1 : 0)
                                            .frame(width: 12)
                                        Text(group.displayTitle)
                                            .font(.system(size: 11, weight: isCurrentGroup ? .semibold : .regular))
                                            .monospacedDigit()
                                        if group.isHiDPI {
                                            SubtleTag(text: "HiDPI", tint: .green)
                                        }
                                        Spacer()
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if group.modes.count == 1 {
                                    Text(primary.refreshRateTitle)
                                        .font(.system(size: 10))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                } else {
                                    Menu {
                                        ForEach(group.modes) { mode in
                                            Button {
                                                onSelectMode(mode)
                                            } label: {
                                                HStack {
                                                    Text(mode.refreshRateTitle)
                                                    if display.currentMode?.id == mode.id {
                                                        Image(systemName: "checkmark")
                                                    }
                                                }
                                            }
                                        }
                                    } label: {
                                        Text(
                                            isCurrentGroup
                                                ? (display.currentMode?.refreshRateTitle ?? primary.refreshRateTitle)
                                                : primary.refreshRateTitle
                                        )
                                        .font(.system(size: 10))
                                        .monospacedDigit()
                                    }
                                    .menuStyle(.borderlessButton)
                                    .fixedSize()
                                }
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background {
                                if isCurrentGroup {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.accentColor.opacity(0.10))
                                }
                            }
                        }
                    }
                }
            }
            .frame(height: min(CGFloat(max(groups.count, 1)) * 26.0 + 8.0, 172.0))
        }
        .padding(8)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        }
    }
}
