import Carbon.HIToolbox
import Foundation

public final class HotKeyService {
    private static let signature: OSType = 0x4D445350 // 'MDSP'

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var actionsByID: [UInt32: HotKeyAction] = [:]
    private var nextID: UInt32 = 1
    private var onTrigger: ((HotKeyAction) -> Void)?

    public init() {}

    deinit {
        unregisterAll()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    public func register(
        bindings: [(action: HotKeyAction, combo: HotKeyCombo)],
        onTrigger: @escaping (HotKeyAction) -> Void
    ) {
        self.onTrigger = onTrigger
        installHandlerIfNeeded()
        unregisterAll()

        for (action, combo) in bindings {
            let id = nextID
            nextID &+= 1
            if nextID == 0 { nextID = 1 }

            let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                combo.keyCode,
                combo.carbonModifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                hotKeyRefs[id] = ref
                actionsByID[id] = action
            }
        }
    }

    public func unregisterAll() {
        for ref in hotKeyRefs.values {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        actionsByID.removeAll()
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let context = Unmanaged.passUnretained(self).toOpaque()
        var handlerRef: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            hotKeyEventCallback,
            1,
            &eventSpec,
            context,
            &handlerRef
        )
        if status == noErr {
            self.eventHandlerRef = handlerRef
        }
    }

    fileprivate func handleHotKey(id: UInt32) {
        guard let action = actionsByID[id], let onTrigger else { return }
        Task { @MainActor in
            onTrigger(action)
        }
    }
}

private func hotKeyEventCallback(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    _ = nextHandler
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }

    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr else { return status }

    let service = Unmanaged<HotKeyService>.fromOpaque(userData).takeUnretainedValue()
    service.handleHotKey(id: hotKeyID.id)
    return noErr
}
