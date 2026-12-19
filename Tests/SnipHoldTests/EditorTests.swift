import AppKit
import XCTest
@testable import SnipHold

@MainActor final class EditorTests: XCTestCase {
    private func preview(_ view: NSView, _ name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["SNIPHOLD_PREVIEWS"] else { return }
        view.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }

    func testPracticeFlow() throws {
        _ = NSApplication.shared
        let session = EditorSession(practice: true)
        let window = session.window, editor = session.editor
        defer { window.close() }
        let welcome = Welcome(shortcut: "⇧⌘2")
        window.contentView = welcome
        welcome.frame = CGRect(x: 0, y: 0, width: 496, height: 450)
        try preview(welcome, "welcome")

        window.contentView = editor
        window.makeFirstResponder(editor)
        XCTAssertTrue(editor.toolbar.isHidden)
        session.drag(872,500,152,112)
        XCTAssertFalse(editor.toolbar.isHidden)
        XCTAssertTrue(editor.bounds.contains(editor.toolbar.frame))
        for button in editor.toolbar.subviews.compactMap({ $0 as? NSButton }) {
            XCTAssertNotNil(button.image, button.toolTip ?? "")
        }
        let base = try session.copy()
        XCTAssertEqual(base.width, 1800)
        XCTAssertEqual(base.height, 970)
        let original = try Export.encode(base)
        session.key("a")
        session.drag(567,170,404,218)
        let withArrow = try Export.encode(session.copy())
        XCTAssertNotEqual(original, withArrow)
        session.key("z", .command)
        XCTAssertEqual(try Export.encode(session.copy()), original)
        session.key("z", [.shift, .command])
        XCTAssertEqual(try Export.encode(session.copy()), withArrow)
        session.key("n")
        session.drag(318,200,318,200)
        session.key("t")
        session.drag(548,134,548,134)
        let field = try XCTUnwrap(editor.subviews.compactMap { $0 as? NSTextField }.first)
        field.stringValue = "Beacon"
        editor.controlTextDidEndEditing(Notification(name: NSControl.textDidEndEditingNotification, object: field))
        session.key("r")
        session.drag(331,192,386,252)
        try preview(editor, "editor")
        let annotated = try session.copy()
        XCTAssertNotEqual(try Export.encode(annotated), withArrow)
        if let directory = ProcessInfo.processInfo.environment["SNIPHOLD_PREVIEWS"] {
            try Export.encode(annotated).write(to: URL(fileURLWithPath: directory).appendingPathComponent("output.png"))
        }
        session.key("v")
        session.drag(872,500,912,540)
        XCTAssertEqual(try session.copy().width, 1900)
        session.key("a", .command)
        XCTAssertEqual(try session.copy().width, 2400)
        session.key("\t", code: 48)
        XCTAssertTrue(editor.toolbar.isHidden)
    }
}

extension EditorTests {
    func testAboutPanelLinksOnlyTheOptionalTip() {
        let credits = App.aboutCredits
        var links: [String] = []
        credits.enumerateAttribute(.link, in: NSRange(location: 0, length: credits.length)) { value, range, _ in
            guard let value else { return }
            XCTAssertEqual((value as? URL)?.absoluteString, "https://ko-fi.com/adrianardeljan")
            links.append(credits.attributedSubstring(from: range).string)
        }
        XCTAssertEqual(links, ["🍺 Buy me a beer"])
        XCTAssertTrue(credits.string.contains("SnipHold is free and always will be."))
    }

    func testWelcomeShortcuts() {
        _ = NSApplication.shared
        let content = Welcome(shortcut: nil)
        let window = WelcomeWindow(contentRect: content.bounds, styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = content
        var triggered = 0
        content.capture = { triggered += 1 }
        for choice in Shortcut.choices {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: choice.flags,
                                         timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                         characters: String(choice.label.suffix(1)), charactersIgnoringModifiers: "",
                                         isARepeat: false, keyCode: UInt16(choice.code))!
            window.captureShortcut = nil
            _ = window.performKeyEquivalent(with: event)
            XCTAssertEqual(triggered, 0)
            window.captureShortcut = choice
            XCTAssertTrue(window.performKeyEquivalent(with: event))
            XCTAssertEqual(triggered, 1)
            triggered = 0
        }
    }
}

@MainActor private final class EditorSession {
    let window: EditorWindow
    let editor: Editor
    var outputs: [Output] = []
    var result: CGImage?

    init(practice: Bool = false) {
        _ = NSApplication.shared
        let frame = CGRect(x: 0, y: 0, width: 1024, height: 668)
        let canvas = CGRect(x: 32, y: 48, width: 960, height: 540)
        window = EditorWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        editor = Editor(size: frame.size, snapshot: Snapshot(image: Coast.image(), canvas: canvas),
                        safe: frame, initial: practice ? nil : canvas)
        window.contentView = editor
        window.makeFirstResponder(editor)
        editor.finish = { [weak self] action, image in
            self?.outputs.append(action)
            self?.result = image
        }
    }

    func key(_ value: String, _ flags: NSEvent.ModifierFlags = [], code: UInt16 = 0) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                    windowNumber: window.windowNumber, context: nil, characters: value,
                                    charactersIgnoringModifiers: value, isARepeat: false, keyCode: code)!
        if !window.performKeyEquivalent(with: event) { editor.keyDown(with: event) }
    }

    func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) {
        let event = NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: editor.frame.height - y),
                                       modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
                                       eventNumber: 0, clickCount: 1, pressure: 1)!
        switch type {
        case .leftMouseDown: editor.mouseDown(with: event)
        case .leftMouseDragged: editor.mouseDragged(with: event)
        case .leftMouseUp: editor.mouseUp(with: event)
        default: XCTFail("Unexpected event")
        }
    }

    func drag(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat) {
        mouse(.leftMouseDown, x, y)
        mouse(.leftMouseDragged, endX, endY)
        mouse(.leftMouseUp, endX, endY)
    }

    func copy() throws -> CGImage {
        result = nil
        key("c", .command)
        XCTAssertEqual(outputs.last, .copy)
        return try XCTUnwrap(result)
    }
}

extension EditorTests {
    func testDeleteAfterMissCannotRemoveCover() throws {
        let s = EditorSession()
        defer { s.window.close() }
        s.key("b")
        s.drag(100, 100, 180, 140)
        s.key("v")
        s.drag(200, 200, 200, 200)
        func isCovered() throws -> Bool {
            let rep = NSBitmapImageRep(cgImage: try s.copy())
            let color = try XCTUnwrap(rep.colorAt(x: 220, y: 180)?.usingColorSpace(.sRGB))
            return color.redComponent + color.greenComponent + color.blueComponent < 0.01
        }
        XCTAssertTrue(try isCovered())
        s.key("", code: 51)
        XCTAssertTrue(try isCovered())
        s.drag(120, 120, 120, 120)
        s.key("a", .command)
        s.key("", code: 51)
        XCTAssertTrue(try isCovered())
        s.drag(120, 120, 120, 120)
        s.key("", code: 117)
        XCTAssertFalse(try isCovered())
        s.key("z", .command)
        XCTAssertTrue(try isCovered())
    }

    func testUnrelatedShortcutsDoNotExportOrCloseEditor() {
        let s = EditorSession()
        defer { s.window.close() }
        s.key("f", .command)
        s.key("f", .control)
        s.key("c", [.command, .option])
        s.key("s", [.command, .control])
        s.key("p", [.command, .shift])
        XCTAssertEqual(s.outputs, [])
        s.key("s", .command)
        s.key("s", [.command, .shift])
        s.key("p", .command)
        s.key("f")
        XCTAssertEqual(s.outputs, [.png, .jpeg, .print, .pin])
    }

    func testNoExportWhileDrawingCover() throws {
        let s = EditorSession()
        defer { s.window.close() }
        s.key("b")
        s.mouse(.leftMouseDown, 100, 100)
        s.mouse(.leftMouseDragged, 160, 160)
        s.key("c", .command)
        s.key("s", .command)
        s.key("f")
        XCTAssertTrue(s.outputs.isEmpty)
        s.mouse(.leftMouseUp, 160, 160)
        _ = try s.copy()
        XCTAssertEqual(s.outputs, [.copy])
    }

    func testDragInsideSmallCropMovesWithoutResizing() throws {
        let s = EditorSession()
        defer { s.window.close() }
        s.editor.deselect()
        s.drag(100, 100, 110, 110)
        XCTAssertEqual(try s.copy().width, 25)
        s.drag(105, 105, 129, 129)
        let moved = try s.copy()
        XCTAssertEqual(moved.width, 25)
        XCTAssertEqual(moved.height, 25)
        s.drag(134, 134, 140, 144)
        let resized = try s.copy()
        XCTAssertEqual(resized.width, 40)
        XCTAssertEqual(resized.height, 50)
    }

    func testToolbarFitsAtWrapThreshold() {
        _ = NSApplication.shared
        for width: CGFloat in [320, 360, 680, 709, 710, 711, 712, 713, 714, 760] {
            let toolbar = Toolbar(maxWidth: width)
            XCTAssertLessThanOrEqual(toolbar.frame.width, width)
            XCTAssertTrue(toolbar.subviews.allSatisfy { toolbar.bounds.contains($0.frame) })
        }
    }
}
