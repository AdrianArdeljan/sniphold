import AppKit
import Carbon.HIToolbox
import ScreenCaptureKit

struct Shortcut {
    let code: Int
    let label: String
    var flags: NSEvent.ModifierFlags = [.command, .shift]
    var modifiers: Int { flags.contains(.control) ? controlKey | optionKey : cmdKey | shiftKey }

    static let choices = [
        Shortcut(code: kVK_ANSI_2, label: "⇧⌘2"),
        Shortcut(code: kVK_ANSI_7, label: "⇧⌘7"),
        Shortcut(code: kVK_ANSI_8, label: "⇧⌘8"),
        Shortcut(code: kVK_ANSI_9, label: "⇧⌘9"),
        Shortcut(code: kVK_ANSI_S, label: "⌃⌥S", flags: [.control, .option])
    ]
}

final class HotKey {
    private static let signature: OSType = 0x53484C44 // SHLD
    private var key: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private(set) var index: Int?
    var action: (() -> Void)?

    init() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, data in
            guard let data, let event else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard result == noErr, id.signature == HotKey.signature else { return OSStatus(eventNotHandledErr) }
            let hotKey = Unmanaged<HotKey>.fromOpaque(data).takeUnretainedValue()
            DispatchQueue.main.async { hotKey.action?() }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    func register(_ newIndex: Int) -> Bool {
        if index == newIndex { return true }
        guard handler != nil, Shortcut.choices.indices.contains(newIndex) else { return false }
        let choice = Shortcut.choices[newIndex]
        var next: EventHotKeyRef?
        let id = EventHotKeyID(signature: HotKey.signature, id: UInt32(newIndex + 1))
        guard RegisterEventHotKey(UInt32(choice.code), UInt32(choice.modifiers), id,
                                  GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &next) == noErr else { return false }
        if let key { UnregisterEventHotKey(key) }
        key = next
        index = newIndex
        return true
    }

    func disable() {
        if let key { UnregisterEventHotKey(key) }
        key = nil
        index = nil
    }

    deinit {
        disable()
        if let handler { RemoveEventHandler(handler) }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    @MainActor static var underPointer: NSScreen? {
        screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? main
    }

    var editorSafeArea: CGRect {
        CGRect(x: visibleFrame.minX - frame.minX, y: frame.maxY - visibleFrame.maxY,
               width: visibleFrame.width, height: visibleFrame.height)
    }
}

enum CaptureError: LocalizedError {
    case permission, screenChanged, render, clipboard
    var errorDescription: String? {
        switch self {
        case .permission: return "SnipHold needs screen recording access."
        case .screenChanged: return "The display configuration changed. Please try another capture."
        case .render: return "The image could not be rendered. Try selecting a different area."
        case .clipboard: return "The clipboard could not accept the image. Try saving it instead."
        }
    }
}

@MainActor enum ScreenCapture {
    struct Frame {
        let display: CGDirectDisplayID
        let image: CGImage
    }

    static func take(_ screens: [NSScreen]) async throws -> [Frame] {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else { throw CaptureError.permission }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let ownApp = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        var frames: [Frame] = []
        for screen in screens {
            guard let display = content.displays.first(where: { $0.displayID == screen.displayID }) else {
                throw CaptureError.screenChanged
            }
            let filter = SCContentFilter(display: display, excludingApplications: ownApp, exceptingWindows: [])
            filter.includeMenuBar = true
            let config = SCStreamConfiguration()
            config.showsCursor = false
            config.width = Int((screen.frame.width * screen.backingScaleFactor).rounded())
            config.height = Int((screen.frame.height * screen.backingScaleFactor).rounded())
            config.captureResolution = .best
            let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
            frames.append(Frame(display: display.displayID, image: image))
        }
        return frames
    }
}
