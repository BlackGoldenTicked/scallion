import AppKit
import Carbon.HIToolbox

/// Carbon-backed global hotkey. Works without Accessibility permission.
final class HotKey {
    struct Modifiers: OptionSet {
        let rawValue: UInt32
        static let command = Modifiers(rawValue: UInt32(cmdKey))
        static let option  = Modifiers(rawValue: UInt32(optionKey))
        static let shift   = Modifiers(rawValue: UInt32(shiftKey))
        static let control = Modifiers(rawValue: UInt32(controlKey))
    }

    private var ref: EventHotKeyRef?
    private static var handlerInstalled = false
    private static var registry: [UInt32: () -> Void] = [:]
    private static var nextID: UInt32 = 1

    init(keyCode: UInt32, modifiers: Modifiers, name: String = "hotkey", handler: @escaping () -> Void) {
        Self.installHandlerIfNeeded()
        let id = Self.nextID
        Self.nextID += 1
        Self.registry[id] = handler

        var hkRef: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x5343414C), id: id) // "SCAL"
        let status = RegisterEventHotKey(keyCode, modifiers.rawValue, hkID,
                                         GetApplicationEventTarget(), 0, &hkRef)
        if status == noErr {
            self.ref = hkRef
        } else {
            NSLog("HotKey '\(name)' register failed: \(status)")
            Self.surfaceFailure(name: name, status: status)
        }
    }

    private static var didShowFailureAlert = false

    /// Carbon's `RegisterEventHotKey` returns `eventHotKeyExistsErr` (-9878)
    /// when another process already owns the combination. Without surfacing it
    /// the app appears broken — silent failure is the worst UX for an
    /// accessory app with no menu bar icon.
    private static func surfaceFailure(name: String, status: OSStatus) {
        guard !didShowFailureAlert else { return }
        didShowFailureAlert = true
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = "Scallion 无法注册全局快捷键"
            alert.informativeText = """
                \(name) 可能已被其他应用占用（Raycast、Alfred、输入法等）。
                请在冲突应用或系统设置中释放该快捷键，然后重启 Scallion。

                错误码: \(status)
                """
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
    }

    private static func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { (_, event, _) -> OSStatus in
            var hkID = EventHotKeyID()
            let res = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                        EventParamType(typeEventHotKeyID),
                                        nil, MemoryLayout<EventHotKeyID>.size, nil, &hkID)
            if res == noErr, let cb = HotKey.registry[hkID.id] {
                DispatchQueue.main.async { cb() }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
