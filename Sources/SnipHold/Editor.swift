import AppKit

@MainActor
final class EditorWindow: NSWindow {
    override var canBecomeKey: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let editor = contentView as? Editor, firstResponder === editor, editor.command(event) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
final class Editor: NSView, NSTextFieldDelegate {
    private enum Drag {
        case select, move(CGRect), resize(Handle, CGRect), draw, shift(Int)
    }

    let snapshot: Snapshot
    let toolbar: Toolbar
    private let background: NSImage
    private let safe: CGRect
    private var selection: CGRect?
    private var marks = History<[Mark]>([])
    private var focus: Int?
    private var tool: Tool = .move
    private var ink = Ink.load()
    private var drag: Drag?
    private var anchor = CGPoint.zero
    private var draft: Mark?
    private var field: NSTextField?
    private var textPoint = CGPoint.zero
    private var hiddenTools = false
    private var pointer: CGPoint?
    private var tracking: NSTrackingArea?
    var didSelect: (() -> Void)?
    var finish: ((Output, CGImage?) -> Void)?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var isOpaque: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    init(size: CGSize, snapshot: Snapshot, safe: CGRect, initial: CGRect?) {
        self.snapshot = snapshot
        self.safe = safe
        self.selection = initial
        self.background = NSImage(cgImage: snapshot.image, size: snapshot.canvas.size)
        self.toolbar = Toolbar(maxWidth: safe.width - 16)
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        addSubview(toolbar)
        toolbar.choose = { [weak self] in self?.choose($0) }
        toolbar.changeInk = { [weak self] ink in
            self?.commitText()
            self?.ink = ink
            ink.remember()
            self?.refresh()
        }
        toolbar.history = { [weak self] in self?.history(redo: $0) }
        toolbar.output = { [weak self] in self?.send($0) }
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func refresh() {
        needsDisplay = true
        toolbar.isHidden = selection == nil || drag != nil || hiddenTools
        guard let r = selection, !toolbar.isHidden else { return }
        let w = toolbar.frame.width, h = toolbar.frame.height
        let x = (r.midX - w / 2).clamped(safe.minX + 8, safe.maxX - w - 8)
        let below = r.maxY + 13
        let above = r.minY - h - 13
        let y = below + h <= safe.maxY - 6 ? below : above >= safe.minY + 6 ? above : safe.maxY - h - 14
        toolbar.setFrameOrigin(CGPoint(x: x.rounded(), y: y.rounded()))
        toolbar.update(tool: tool, ink: ink, canUndo: marks.canUndo, canRedo: marks.canRedo)
    }

    private func choose(_ next: Tool) {
        commitText()
        tool = next
        focus = nil
        window?.makeFirstResponder(self)
        refresh()
        if let pointer { setCursor(at: pointer) }
    }

    func deselect() {
        commitText()
        drag = nil
        draft = nil
        focus = nil
        selection = nil
        refresh()
    }

    private func history(redo: Bool) {
        commitText()
        focus = nil
        if redo { marks.redo() } else { marks.undo() }
        refresh()
    }

    private func send(_ action: Output) {
        commitText()
        if action == .cancel { finish?(.cancel, nil); return }
        guard let selection else { return }
        finish?(action, snapshot.render(selection: selection, marks: marks.current))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        NSColor.graphite.setFill()
        bounds.fill()
        background.draw(in: snapshot.canvas, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        let mask = NSBezierPath(rect: snapshot.canvas)
        if let selection { mask.appendRect(selection) }
        mask.windingRule = .evenOdd
        NSColor(rgb: 0x070E17, alpha: 0.50).setFill()
        mask.fill()
        guard let r = selection else {
            let label = "Drag to capture    ·    ⌘A  Full screen    ·    Esc  Cancel"
            pill(label, center: CGPoint(x: safe.midX, y: safe.maxY - 58))
            if let p = pointer, snapshot.canvas.contains(p) { loupe(at: p, in: c) }
            return
        }

        c.saveGState()
        c.clip(to: r)
        for (i, mark) in marks.current.enumerated() {
            if case .shift(let index) = drag, index == i { continue }
            mark.draw(in: c)
        }
        draft?.draw(in: c)
        if let focus, drag == nil {
            c.setStrokeColor(NSColor.seafoam.cgColor)
            c.setLineWidth(1)
            c.setLineDash(phase: 0, lengths: [4, 3])
            c.stroke(marks.current[focus].bounds.insetBy(dx: -5, dy: -5))
        }
        c.restoreGState()

        c.setLineWidth(1.5)
        c.setStrokeColor(NSColor.seafoam.cgColor)
        c.stroke(r.insetBy(dx: -0.75, dy: -0.75))
        if tool == .move && drag == nil && !hiddenTools {
            for h in Handle.allCases {
                let dot = CGRect(origin: h.position(in: r), size: .zero).insetBy(dx: -4, dy: -4)
                c.setFillColor(NSColor.white.cgColor)
                c.fillEllipse(in: dot)
                c.setLineWidth(1.5)
                c.setStrokeColor(NSColor(rgb: 0x149C86).cgColor)
                c.strokeEllipse(in: dot)
            }
        }
        if !hiddenTools && (r.minY >= safe.minY + 30 || drag != nil || r != snapshot.canvas) {
            let px = snapshot.pixels(r)
            let y = r.minY >= safe.minY + 30 ? r.minY - 20 : r.minY + 20
            let center = CGPoint(x: (r.minX + 59).clamped(safe.minX + 75, safe.maxX - 75),
                                 y: y.clamped(safe.minY + 15, safe.maxY - 15))
            pill("\(Int(px.width)) × \(Int(px.height))", center: center, small: true)
        }
    }

    private func pill(_ string: String, center: CGPoint, small: Bool = false) {
        let font: NSFont = small ? .monospacedDigitSystemFont(ofSize: 12, weight: .semibold) : .systemFont(ofSize: 14, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
        let size = (string as NSString).size(withAttributes: attrs)
        let point = CGPoint(x: (center.x - size.width / 2).rounded(), y: (center.y - size.height / 2).rounded())
        let box = CGRect(origin: point, size: size).insetBy(dx: small ? -10 : -18, dy: small ? -5 : -12)
        NSColor.graphite.withAlphaComponent(0.97).setFill()
        NSBezierPath(roundedRect: box, xRadius: 10, yRadius: 10).fill()
        (string as NSString).draw(at: point, withAttributes: attrs)
    }

    private func loupe(at point: CGPoint, in c: CGContext) {
        let x = point.x + (point.x + 122 < safe.maxX ? 22 : -114)
        let y = point.y + (point.y + 122 < safe.maxY ? 22 : -114)
        let box = CGRect(x: x, y: y, width: 92, height: 92)
        let path = NSBezierPath(ovalIn: box)
        c.saveGState()
        path.addClip()
        NSColor.graphite.setFill()
        box.fill()
        c.interpolationQuality = .none
        let origin = snapshot.canvas.origin
        let zoom = CGRect(x: box.midX - (point.x - origin.x) * 5, y: box.midY - (point.y - origin.y) * 5,
                          width: snapshot.canvas.width * 5, height: snapshot.canvas.height * 5)
        background.draw(in: zoom, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
        c.setFillColor(NSColor(rgb: 0x0B9884, alpha: 0.8).cgColor)
        c.fill(CGRect(x: box.midX, y: y, width: 1, height: 92))
        c.fill(CGRect(x: x, y: box.midY, width: 92, height: 1))
        c.restoreGState()
        NSColor.white.setStroke()
        path.lineWidth = 2
        path.stroke()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.activeAlways, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited, .cursorUpdate],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    private func position(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }
    private func handle(at p: CGPoint, in r: CGRect) -> Handle? {
        // Leave room to move even a small crop. Overlapping targets prefer the nearest handle.
        let radius = r.contains(p) ? min(8, r.width / 3, r.height / 3) : 8
        func distance(_ h: Handle) -> CGFloat { h.position(in: r).distance(to: p) }
        guard let h = Handle.allCases.min(by: { distance($0) < distance($1) }), distance(h) < radius else { return nil }
        return h
    }
    private func setCursor(at p: CGPoint) {
        if !toolbar.isHidden && toolbar.frame.contains(p) { NSCursor.pointingHand.set(); return }
        if let r = selection {
            if tool == .move, let h = handle(at: p, in: r) {
                (h.x == 0 ? NSCursor.resizeUpDown : h.y == 0 ? NSCursor.resizeLeftRight : NSCursor.crosshair).set()
                return
            }
            if r.contains(p) && tool == .move { NSCursor.openHand.set(); return }
            if r.contains(p) && tool == .text { NSCursor.iBeam.set(); return }
        }
        NSCursor.crosshair.set()
    }
    override func cursorUpdate(with event: NSEvent) { setCursor(at: position(event)) }
    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) { pointer = nil; if selection == nil { needsDisplay = true } }
    override func mouseMoved(with event: NSEvent) {
        pointer = position(event)
        setCursor(at: position(event))
        if selection == nil { needsDisplay = true }
    }
    override func rightMouseDown(with event: NSEvent) {
        if selection != nil { toolbar.showInk() } else { send(.cancel) }
    }

    override func mouseDown(with event: NSEvent) {
        commitText()
        window?.makeKey()
        window?.makeFirstResponder(self)
        let p = position(event)
        anchor = p
        focus = nil
        if let r = selection, tool == .move, let h = handle(at: p, in: r) {
            drag = .resize(h, r)
        } else if let r = selection, r.contains(p) {
            switch tool {
            case .move:
                if let i = marks.current.lastIndex(where: { $0.hit(p) }) {
                    focus = i
                    drag = .shift(i)
                    draft = marks.current[i]
                } else if event.clickCount == 2 {
                    send(.copy)
                    return
                } else {
                    drag = .move(r)
                }
                NSCursor.closedHand.set()
            case .text: beginText(at: p)
            case .number:
                let next = 1 + (marks.current.filter { $0.tool == .number }.compactMap { Int($0.text) }.max() ?? 0)
                marks.commit(marks.current + [Mark(tool: tool, ink: ink, points: [p], text: String(next))])
            default:
                drag = .draw
                draft = Mark(tool: tool, ink: ink, points: [p])
            }
        } else if snapshot.canvas.contains(p) {
            didSelect?()
            drag = .select
            tool = .move
            selection = CGRect(origin: p, size: .zero)
        }
        refresh()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag else { return }
        let point = position(event).bounded(by: snapshot.canvas)
        let delta = point.minus(anchor)
        switch drag {
        case .select: selection = CGRect(between: anchor, and: point)
        case .move(let old): selection = old.shifted(delta, within: snapshot.canvas)
        case .resize(let h, let old): selection = h.resize(old, by: delta, within: snapshot.canvas)
        case .draw: draft?.extend(to: point, constrain: event.modifierFlags.contains(.shift))
        case .shift(let i): draft = marks.current[i].translated(delta)
        }
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let drag else { return }
        mouseDragged(with: event)
        switch drag {
        case .select:
            if let r = selection, r.width < min(2, snapshot.canvas.width) || r.height < min(2, snapshot.canvas.height) {
                selection = nil
            }
        case .draw:
            if let d = draft, d.tool == .pen || d.tool == .marker || d.start.distance(to: d.end) > 1 {
                marks.commit(marks.current + [d])
            }
        case .shift(let i):
            if let draft, draft.start != marks.current[i].start {
                var changed = marks.current
                changed[i] = draft
                marks.commit(changed)
            }
        default: break
        }
        self.drag = nil
        draft = nil
        setCursor(at: position(event))
        refresh()
    }

    private func beginText(at point: CGPoint) {
        textPoint = point
        let input = NSTextField(frame: CGRect(x: point.x - 3, y: point.y - 3, width: max(80, min(480, bounds.maxX - point.x)),
                                              height: ceil(ink.font.pointSize * 1.3 + 6)))
        input.font = ink.font
        input.textColor = ink.color
        input.backgroundColor = ink.hue == 7 ? .white : .graphite
        input.isBezeled = false
        input.isBordered = true
        input.focusRingType = .none
        input.delegate = self
        input.usesSingleLineMode = true
        field = input
        addSubview(input)
        window?.makeFirstResponder(input)
    }

    func controlTextDidEndEditing(_ obj: Notification) { commitText() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        if command == #selector(cancelOperation(_:)) { commitText(cancel: true); return true }
        if command == #selector(insertNewline(_:)) { commitText(); return true }
        return false
    }

    private func commitText(cancel: Bool = false) {
        guard let input = field else { return }
        field = nil
        let value = input.stringValue
        input.delegate = nil
        input.removeFromSuperview()
        window?.makeFirstResponder(self)
        if !cancel && !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            marks.commit(marks.current + [Mark(tool: .text, ink: ink, points: [textPoint], text: value)])
        }
        refresh()
    }

    @discardableResult func command(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard drag == nil, flags == .command || flags == [.command, .shift] else { return false }
        let shift = flags.contains(.shift)
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c" where !shift: send(.copy)
        case "s": send(shift ? .jpeg : .png)
        case "p" where !shift: send(.print)
        case "w" where !shift: send(.cancel)
        case "z": history(redo: shift)
        case "a" where !shift:
            didSelect?()
            focus = nil
            selection = snapshot.canvas
            refresh()
        default: return false
        }
        return true
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { send(.cancel); return }
        guard drag == nil, !command(event), selection != nil,
              event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return }
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        switch event.keyCode {
        case 36, 76: send(.copy)
        case 48: hiddenTools.toggle(); refresh()
        case 51, 117:
            if let i = focus {
                var changed = marks.current
                changed.remove(at: i)
                marks.commit(changed)
                focus = nil
                refresh()
            }
        case 123...126:
            let delta = CGPoint(x: event.keyCode == 123 ? -step : event.keyCode == 124 ? step : 0,
                                y: event.keyCode == 125 ? step : event.keyCode == 126 ? -step : 0)
            if let i = focus {
                var changed = marks.current
                changed[i] = changed[i].translated(delta)
                marks.commit(changed)
            } else {
                selection = selection?.shifted(delta, within: snapshot.canvas)
            }
            refresh()
        default:
            let key = event.charactersIgnoringModifiers?.lowercased()
            if key == "c" { toolbar.showInk() }
            if key == "f" { send(.pin) }
            if let t = Tool.allCases.first(where: { $0.info.key == key }) { choose(t) }
        }
    }
}
