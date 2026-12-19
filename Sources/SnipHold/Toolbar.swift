import AppKit

extension NSImage {
    static func glyph(_ name: String, size: CGFloat = 15, bold: Bool = false) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: bold ? .semibold : .medium))
    }
}

@MainActor
final class ActionButton: NSButton {
    enum Style { case plain, primary, secondary }
    var pressed: (() -> Void)?
    var selected = false { didSet { needsDisplay = true } }
    var swatch: NSColor? { didSet { needsDisplay = true } }
    var style: Style = .plain
    private var hover = false { didSet { needsDisplay = true } }
    private var tracking: NSTrackingArea?

    init(_ symbol: String, label: String = "", tip: String, width: CGFloat = 31, height: CGFloat = 32,
         style: Style = .plain, action: @escaping () -> Void) {
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: height))
        self.style = style
        title = label
        image = .glyph(symbol, size: height > 35 ? 16 : 15, bold: style == .primary)
        font = .systemFont(ofSize: height > 35 ? 14 : 13, weight: .semibold)
        setButtonType(.momentaryChange)
        isBordered = false
        focusRingType = .none
        toolTip = tip
        setAccessibilityLabel(tip)
        target = self
        self.action = #selector(run)
        pressed = action
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc private func run() { pressed?() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hover = true }
    override func mouseExited(with event: NSEvent) { hover = false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func draw(_ dirtyRect: NSRect) {
        let active = isEnabled && (hover || isHighlighted)
        let color: NSColor = style == .primary ? .graphite : selected ? .seafoam : .white
        let background: NSColor
        if style == .primary {
            background = isHighlighted ? NSColor(rgb: 0x2CC6A4) : active ? NSColor(rgb: 0x96FFDF) : .seafoam
        } else if selected {
            background = .seafoam.withAlphaComponent(active ? 0.28 : 0.16)
        } else {
            background = .white.withAlphaComponent(isHighlighted ? 0.2 : active ? 0.14 : style == .secondary ? 0.08 : 0)
        }
        let r: CGFloat = bounds.height > 35 ? 11 : 8
        background.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r).fill()
        if let swatch {
            let circle = NSBezierPath(ovalIn: CGRect(x: bounds.midX-9, y: bounds.midY-9, width: 18, height: 18))
            swatch.setFill()
            circle.fill()
            NSColor.white.withAlphaComponent(0.65).setStroke()
            circle.stroke()
            return
        }
        let ink = color.withAlphaComponent(isEnabled ? 1 : 0.3)
        let attrs: [NSAttributedString.Key: Any] = [.font: font!, .foregroundColor: ink]
        let textSize = (title as NSString).size(withAttributes: attrs)
        let iconSize = image?.size ?? .zero
        let gap: CGFloat = title.isEmpty || image == nil ? 0 : 6
        let x = ((bounds.width - iconSize.width - gap - textSize.width) / 2).rounded()
        if let image {
            let rect = CGRect(x: x, y: (bounds.midY - iconSize.height / 2).rounded(), width: iconSize.width, height: iconSize.height)
            let c = NSGraphicsContext.current!.cgContext
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            ink.setFill()
            rect.fill(using: .sourceIn)
            c.endTransparencyLayer()
        }
        (title as NSString).draw(at: CGPoint(x: x + iconSize.width + gap, y: (bounds.midY - textSize.height / 2).rounded()), withAttributes: attrs)
    }
}

enum Output {
    case copy, png, jpeg, print, pin, share, cancel
}

@MainActor
final class Toolbar: NSView {
    var choose: ((Tool) -> Void)?
    var changeInk: ((Ink) -> Void)?
    var history: ((Bool) -> Void)?
    var output: ((Output) -> Void)?
    private var tools: [Tool: ActionButton] = [:]
    private var ink = Ink()
    private var swatch: ActionButton!
    private var undo: ActionButton!
    private var redo: ActionButton!
    private var more: ActionButton!
    private(set) var share: ActionButton!
    override var isFlipped: Bool { true }

    init(maxWidth: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor(rgb: 0x19212A).cgColor
        layer?.cornerRadius = 14
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.17).cgColor
        shadow = NSShadow()
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.38
        layer?.shadowRadius = 10
        layer?.shadowOffset = CGSize(width: 0, height: -3)
        appearance = NSAppearance(named: .darkAqua)
        let narrow = maxWidth < 714
        let w: CGFloat = min(32, max(22, floor((maxWidth - 30) / 11)))
        var x: CGFloat = 6
        var y: CGFloat = 6
        func insert(_ b: ActionButton) -> ActionButton {
            b.setFrameOrigin(CGPoint(x: x, y: y))
            addSubview(b)
            x += b.frame.width + 1
            return b
        }
        func divider() {
            let line = NSView(frame: CGRect(x: x + 5, y: y + 6, width: 1, height: 20))
            line.wantsLayer = true
            line.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.16).cgColor
            addSubview(line)
            x += 12
        }
        for tool in Tool.allCases {
            let info = tool.info
            tools[tool] = insert(ActionButton(info.symbol, tip: "\(info.name)   \(info.key.uppercased())", width: w) {
                [weak self] in self?.choose?(tool)
            })
        }
        swatch = insert(ActionButton("circle.fill", tip: "Color and size   C", width: w) { [weak self] in self?.showInk() })
        let rowWidth = x
        if narrow { x = 6; y = 44 } else { divider() }
        undo = insert(ActionButton("arrow.uturn.backward", tip: "Undo   ⌘Z", width: w) { [weak self] in self?.history?(false) })
        redo = insert(ActionButton("arrow.uturn.forward", tip: "Redo   ⇧⌘Z", width: w) { [weak self] in self?.history?(true) })
        divider()
        func action(_ symbol: String, _ tip: String, _ output: Output, primary: Bool = false) -> ActionButton {
            insert(ActionButton(symbol, label: primary ? "Copy" : "", tip: tip, width: primary ? 80 : w,
                                style: primary ? .primary : .plain) { [weak self] in self?.output?(output) })
        }
        _ = action("pin", "Pin above other windows   F", .pin)
        share = action("square.and.arrow.up", "Share…", .share)
        _ = action("square.and.arrow.down", "Save PNG…   ⌘S", .png)
        more = insert(ActionButton("ellipsis", tip: "More actions", width: w) { [weak self] in self?.showMore() })
        x += 4
        _ = action("doc.on.doc", "Copy   ⌘C or Return", .copy, primary: true)
        _ = action("xmark", "Cancel   Esc", .cancel)
        setFrameSize(CGSize(width: max(rowWidth, x) + 5, height: y + 38))
    }
    required init?(coder: NSCoder) { fatalError() }
    func update(tool: Tool, ink: Ink, canUndo: Bool, canRedo: Bool) {
        for (t, b) in tools { b.selected = t == tool }
        self.ink = ink
        swatch.swatch = ink.color
        undo.isEnabled = canUndo
        redo.isEnabled = canRedo
    }
    func showInk() {
        let menu = NSMenu()
        for (i, entry) in Ink.palette.enumerated() {
            let item = menu.addItem(withTitle: entry.0, action: #selector(pickInk), keyEquivalent: "")
            item.target = self
            item.tag = i
            item.state = i == ink.hue ? .on : .off
            item.image = NSImage(size: CGSize(width: 18, height: 18), flipped: false) { rect in
                NSColor(rgb: entry.1).setFill()
                NSBezierPath(ovalIn: rect.insetBy(dx: 2, dy: 2)).fill()
                return true
            }
        }
        menu.addItem(.separator())
        for (i, title) in ["Fine", "Medium", "Thick", "Bold"].enumerated() {
            let item = menu.addItem(withTitle: "\(title)  ·  \(Int(Ink.widths[i])) pt", action: #selector(pickInk), keyEquivalent: "")
            item.target = self
            item.tag = 100 + i
            item.state = i == ink.weight ? .on : .off
        }
        menu.popUp(positioning: nil, at: NSPoint(x: swatch.frame.minX, y: swatch.frame.maxY + 4), in: self)
    }

    @objc private func pickInk(_ item: NSMenuItem) {
        if item.tag >= 100 { ink.weight = item.tag - 100 } else { ink.hue = item.tag }
        changeInk?(ink)
    }

    private func showMore() {
        let menu = NSMenu()
        for (index, title) in ["Save JPEG…", "Print…"].enumerated() {
            let item = menu.addItem(withTitle: title, action: #selector(extra), keyEquivalent: index == 1 ? "p" : "")
            item.tag = index
            item.target = self
        }
        menu.popUp(positioning: nil, at: NSPoint(x: more.frame.minX, y: more.frame.maxY + 4), in: self)
    }
    @objc private func extra(_ sender: NSMenuItem) {
        let action: Output = sender.tag == 0 ? .jpeg : .print
        DispatchQueue.main.async { [weak self] in self?.output?(action) }
    }
}
