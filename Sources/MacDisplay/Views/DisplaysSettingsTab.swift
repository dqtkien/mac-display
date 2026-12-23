import MacDisplayCore
import SwiftUI

struct DisplaysSettingsTab: View {
    @Bindable var controller: AppController
    @State private var searchText = ""
    @State private var includeLoDPI = true
    @State private var hoveredModeID: String?

    private var selectedDisplay: DisplayInfo? {
        if let id = controller.selectedDisplayIDForSettings,
           let match = controller.displays.first(where: { $0.displayID == id }) {
            return match
        }
        return controller.displays.first
    }

    var body: some View {
        VStack(spacing: 0) {
            if !controller.displays.isEmpty {
                displayThumbnailStrip
                    .padding(.top, 10)
                    .padding(.bottom, 6)
            }

            if let display = selectedDisplay {
                Form {
                    overviewSection(for: display)
                    resolutionsSection(for: display)
                    hardwareDetailsSection(for: display)
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
            } else {
                ContentUnavailableView("No Displays Found", systemImage: "display")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var displayThumbnailStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .bottom, spacing: 24) {
                ForEach(controller.displays) { display in
                    let isSelected = selectedDisplay?.displayID == display.displayID
                    Button {
                        withAnimation(.snappy(duration: 0.18)) {
                            controller.selectedDisplayIDForSettings = display.displayID
                        }
                    } label: {
                        VStack(spacing: 6) {
                            DisplayThumbnailView(display: display, isSelected: isSelected)

                            VStack(spacing: 1) {
                                HStack(spacing: 4) {
                                    Text(display.name)
                                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                                        .foregroundStyle(isSelected ? .primary : .secondary)
                                        .lineLimit(1)
                                    if display.isMain {
                                        Circle()
                                            .fill(Color.accentColor)
                                            .frame(width: 5, height: 5)
                                    }
                                }
                                Text(display.isEnabled ? (display.currentMode?.displayTitle ?? "Active") : "Turned Off")
                                    .font(.system(size: 10))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
        }
    }

    private func overviewSection(for display: DisplayInfo) -> some View {
        Section {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(display.name)
                            .font(.headline)
                            .lineLimit(1)
                        if display.isMain { SubtleTag(text: "Main", tint: .blue) }
                        if display.isBuiltin { SubtleTag(text: "Built-in") }
                        if display.isVirtual { SubtleTag(text: "Virtual", tint: .purple) }
                        if controller.hasInstalledOverride(for: display) {
                            SubtleTag(text: "Override", tint: .green)
                        }
                    }

                    if let mode = display.currentMode, display.isEnabled {
                        HStack(spacing: 6) {
                            Text(mode.displayTitle)
                                .font(.system(size: 13, weight: .medium))
                                .monospacedDigit()
                            Text("·")
                                .foregroundStyle(.tertiary)
                            Text(mode.backingTitle)
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            if !mode.refreshRateTitle.isEmpty {
                                Text("·")
                                    .foregroundStyle(.tertiary)
                                Text(mode.refreshRateTitle)
                                    .font(.system(size: 12))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            if mode.isHiDPI {
                                SubtleTag(text: "HiDPI", tint: .green)
                            }
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    } else {
                        Text("Turned Off")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            if !display.isVirtual {
                Toggle("Display Active", isOn: Binding(
                    get: { display.isEnabled },
                    set: { controller.setDisplayEnabled(display, enabled: $0) }
                ))
                .disabled(!controller.canTogglePower || (display.isEnabled && controller.isTurningOffBlocked(for: display)))
            }

            if display.isEnabled && !display.isMirrored {
                LabeledContent("Main Display") {
                    if display.isMain {
                        Text("Primary")
                            .foregroundStyle(.secondary)
                    } else {
                        Button("Set as Main") {
                            controller.setMainDisplay(display)
                        }
                        .controlSize(.small)
                    }
                }
            }

            if display.isMirrored {
                LabeledContent("Mirroring") {
                    Button("Stop Mirroring") {
                        controller.unmirrorDisplay(display)
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    private func resolutionsSection(for display: DisplayInfo) -> some View {
        let preferred = controller.settings.preferredModes[display.identity.stableKey]
        let groups = filteredGroups(for: display)

        return Section {
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    TextField("Filter resolution (e.g. 2048, 120)...", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.primary.opacity(0.06)))

                Picker("Mode Filter", selection: $includeLoDPI) {
                    Text("HiDPI").tag(false)
                    Text("All").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 126)
            }

            if groups.isEmpty {
                Text("No matching resolutions.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(groups) { group in
                    ForEach(group.modes) { mode in
                        let isCurrent = display.currentMode?.id == mode.id
                        let isPreferred = preferred.map {
                            $0.logicalWidth == mode.logicalWidth
                                && $0.logicalHeight == mode.logicalHeight
                                && $0.isHiDPI == mode.isHiDPI
                                && abs(($0.preferredRefreshRate ?? mode.refreshRate) - mode.refreshRate) < 0.2
                        } ?? false
                        let isHovered = hoveredModeID == mode.id

                        HStack(spacing: 8) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.accentColor)
                                .opacity(isCurrent ? 1 : 0)
                                .frame(width: 16)

                            Text(mode.displayTitle)
                                .font(.system(size: 12.5, weight: isCurrent ? .semibold : .regular))
                                .monospacedDigit()
                                .frame(width: 88, alignment: .leading)
                                .lineLimit(1)

                            Text(mode.backingTitle)
                                .font(.system(size: 11.5))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 88, alignment: .leading)
                                .lineLimit(1)

                            if mode.isHiDPI {
                                SubtleTag(text: "HiDPI", tint: .green)
                            } else {
                                SubtleTag(text: "LoDPI")
                            }
                            if mode.isNative {
                                SubtleTag(text: "Native", tint: .blue)
                            }

                            Spacer()

                            Text(mode.refreshRateTitle)
                                .font(.system(size: 11.5))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            Button {
                                controller.setPreferredMode(isPreferred ? nil : mode, for: display)
                            } label: {
                                Image(systemName: isPreferred ? "star.fill" : "star")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(isPreferred ? .orange : .secondary.opacity(0.65))
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                            .help(isPreferred ? "Remove preferred resolution" : "Pin as preferred resolution")
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isCurrent ? Color.accentColor.opacity(0.08) : (isHovered ? Color.primary.opacity(0.05) : Color.clear))
                        }
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            if hovering {
                                hoveredModeID = mode.id
                            } else if hoveredModeID == mode.id {
                                hoveredModeID = nil
                            }
                        }
                        .onTapGesture {
                            guard display.isEnabled, !isCurrent else { return }
                            controller.applyMode(mode, to: display)
                        }
                    }
                }
            }
        } header: {
            Text("Resolutions")
        } footer: {
            Text("Click any row to switch resolution. Click ★ to pin a preferred mode for auto-apply on connect.")
        }
    }

    private func hardwareDetailsSection(for display: DisplayInfo) -> some View {
        let preferred = controller.settings.preferredModes[display.identity.stableKey]
        return Section("Hardware Details") {
            LabeledContent("Vendor ID") {
                Text("0x\(display.identity.vendorHex) (\(String(display.identity.vendorID)))")
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            LabeledContent("Product ID") {
                Text("0x\(display.identity.productHex) (\(String(display.identity.productID)))")
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            LabeledContent("Serial Number") {
                Text(String(display.identity.serialNumber))
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            LabeledContent("Rotation") {
                Text("\(Int(display.rotation.rounded()))°")
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            LabeledContent("UUID") {
                Text(display.identity.uuid ?? "—")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if let preferred {
                LabeledContent("Preferred Mode") {
                    HStack(spacing: 8) {
                        Text(preferred.title)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.orange)
                        Button("Clear") {
                            controller.setPreferredMode(nil, for: display)
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    private func filteredGroups(for display: DisplayInfo) -> [DisplayResolutionGroup] {
        let base = DisplayModeCatalog.groupedModes(display.availableModes, includeLoDPI: includeLoDPI)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return base }
        return base.compactMap { group in
            let matchesGroup = group.displayTitle.lowercased().contains(query)
                || group.backingTitle.lowercased().contains(query)
                || "\(group.logicalWidth)x\(group.logicalHeight)".contains(query)
                || (group.isHiDPI && "hidpi".contains(query))
            let matchedModes = group.modes.filter { mode in
                matchesGroup || mode.refreshRateTitle.lowercased().contains(query)
            }
            guard !matchedModes.isEmpty else { return nil }
            return DisplayResolutionGroup(
                logicalWidth: group.logicalWidth,
                logicalHeight: group.logicalHeight,
                pixelWidth: group.pixelWidth,
                pixelHeight: group.pixelHeight,
                isHiDPI: group.isHiDPI,
                isNative: group.isNative,
                modes: matchedModes
            )
        }
    }
}
