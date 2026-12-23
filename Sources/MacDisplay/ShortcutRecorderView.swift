import AppKit
import Carbon.HIToolbox
import MacDisplayCore
import SwiftUI

struct ShortcutRecorderView: NSViewRepresentable {
    @Binding var combo: HotKeyCombo?
    var onChanged: (HotKeyCombo?) -> Void

    func makeNSView(context: Context) -> ShortcutRecorderButton {
        let button = ShortcutRecorderButton()
        button.combo = combo
        button.onComboChanged = { newCombo in
            combo = newCombo
            onChanged(newCombo)
        }
        return button
    }

    func updateNSView(_ nsView: ShortcutRecorderButton, context: Context) {
        if !nsView.isRecording {
            nsView.combo = combo
        }
    }
}

final class ShortcutRecorderButton: NSButton {
    var combo: HotKeyCombo? {
        didSet { updateAppearance() }
    }
    var onComboChanged: ((HotKeyCombo?) -> Void)?
    private(set) var isRecording = false {
        didSet { updateAppearance() }
    }
    private var localMonitor: Any?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        wantsLayer = true
        font = .monospacedSystemFont(ofSize: 11.5, weight: .semibold)
        alignment = .center
        target = self
        action = #selector(toggleRecording)
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        stopRecording()
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 136, height: 26)
    }

    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2.0
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateAppearance()
    }

    @objc private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        isRecording = true
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleKeyDown(event)
        }
    }

    private func stopRecording() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        isRecording = false
    }

    private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        let keyCode = Int(event.keyCode)

        if keyCode == kVK_Escape {
            stopRecording()
            return nil
        }

        let mods = HotKeyCombo.carbonModifiers(from: event.modifierFlags)
        if (keyCode == kVK_Delete || keyCode == kVK_ForwardDelete) && mods == 0 {
            combo = nil
            stopRecording()
            onComboChanged?(nil)
            return nil
        }

        let candidate = HotKeyCombo(keyCode: UInt32(event.keyCode), carbonModifiers: mods)
        guard candidate.hasRequiredModifier else {
            NSSound.beep()
            return nil
        }

        combo = candidate
        stopRecording()
        onComboChanged?(candidate)
        return nil
    }

    private func updateAppearance() {
        guard let layer else { return }
        layer.cornerRadius = max(13, bounds.height / 2.0)

        let text: String
        let textColor: NSColor
        if isRecording {
            text = "Type shortcut…"
            textColor = .controlAccentColor
            layer.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.16).cgColor
            layer.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.85).cgColor
            layer.borderWidth = 1.5
            layer.shadowColor = NSColor.controlAccentColor.cgColor
            layer.shadowOpacity = 0.35
            layer.shadowRadius = 6
            layer.shadowOffset = .zero
        } else if let combo {
            text = combo.displayString
            textColor = .labelColor
            layer.backgroundColor = NSColor.labelColor.withAlphaComponent(0.08).cgColor
            layer.borderColor = NSColor.labelColor.withAlphaComponent(0.18).cgColor
            layer.borderWidth = 0.8
            layer.shadowOpacity = 0.0
        } else {
            text = "Click to record"
            textColor = .secondaryLabelColor
            layer.backgroundColor = NSColor.labelColor.withAlphaComponent(0.04).cgColor
            layer.borderColor = NSColor.labelColor.withAlphaComponent(0.12).cgColor
            layer.borderWidth = 0.8
            layer.shadowOpacity = 0.0
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        attributedTitle = NSAttributedString(
            string: text,
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: combo != nil || isRecording ? .semibold : .regular),
                .foregroundColor: textColor,
                .paragraphStyle: paragraph
            ]
        )
    }
}
