import AppKit

@MainActor final class Welcome: NSView {
    override var isFlipped: Bool { true }
    private let scene = NSImage(cgImage: Coast.image(), size: NSSize(width: 1200, height: 675))
    let shortcut: String?
    var capture: (() -> Void)?
    var practice: (() -> Void)?

    init(shortcut: String?) {
        self.shortcut = shortcut
        super.init(frame: CGRect(x: 0, y: 0, width: 496, height: 450))
        let demo = ActionButton("photo", label: "Try Sample", tip: "Practice on a sample image", width: 191, height: 44,
                                style: .secondary) { [weak self] in self?.practice?() }
        let start = ActionButton("viewfinder", label: "Capture Area", tip: "Select an area of the screen", width: 233, height: 44,
                                 style: .primary) { [weak self] in self?.capture?() }
        demo.setFrameOrigin(CGPoint(x: 30, y: 348))
        start.setFrameOrigin(CGPoint(x: 233, y: 348))
        start.keyEquivalent = "\r"
        addSubview(demo)
        addSubview(start)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let c = NSGraphicsContext.current!.cgContext
        NSColor.graphite.setFill()
        bounds.fill()
        c.saveGState()
        let hero = CGRect(x: 0, y: 0, width: bounds.width, height: 208)
        c.clip(to: hero)
        scene.draw(in: CGRect(x: 0, y: -39, width: 496, height: 279), from: .zero, operation: .copy,
                   fraction: 1, respectFlipped: true, hints: nil)
        let crop = CGRect(x: 108, y: 37, width: 280, height: 134)
        let mask = NSBezierPath(rect: hero)
        mask.appendRect(crop)
        mask.windingRule = .evenOdd
        NSColor(rgb: 0x041D2A, alpha: 0.32).setFill()
        mask.fill()
        c.setLineWidth(1.5)
        c.setStrokeColor(NSColor.white.cgColor)
        c.stroke(crop)
        c.setFillColor(NSColor.white.cgColor)
        for h in Handle.allCases {
            c.fillEllipse(in: CGRect(origin: h.position(in: crop), size: .zero).insetBy(dx: -3.4, dy: -3.4))
        }
        c.translateBy(x: crop.maxX - 4, y: crop.maxY - 6)
        c.setLineJoin(.round)
        c.move(to: .zero)
        for (x, y) in [(3,27),(10,20),(16,31),(21,28),(14,17),(24,15)] { c.addLine(to: CGPoint(x: x, y: y)) }
        c.closePath()
        c.setFillColor(NSColor.graphite.cgColor)
        c.setLineWidth(2)
        c.setShadow(offset: CGSize(width: 0, height: -2), blur: 4, color: NSColor.black.withAlphaComponent(0.4).cgColor)
        c.drawPath(using: .fillStroke)
        c.restoreGState()

        func label(_ text: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat,
                   weight: NSFont.Weight = .regular, color: NSColor = .white, center: Bool = false) {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color]
            let width = (text as NSString).size(withAttributes: attrs).width
            let point = CGPoint(x: center ? (x - width / 2).rounded() : x, y: y)
            (text as NSString).draw(at: point, withAttributes: attrs)
        }
        label("SnipHold", 30, 228, size: 30, weight: .bold)
        if let shortcut {
            var right: CGFloat = 466
            for key in shortcut.reversed() {
                let rect = CGRect(x: right - 33, y: 232, width: 33, height: 30)
                let path = NSBezierPath(roundedRect: rect, xRadius: 7, yRadius: 7)
                NSColor(rgb: 0x24353D).setFill()
                path.fill()
                NSColor(rgb: 0x40525A).setStroke()
                path.stroke()
                label(String(key), rect.midX, rect.minY + 5, size: 16, weight: .semibold, color: .seafoam, center: true)
                right -= 38
            }
        }
        let light = NSColor(rgb: 0xC7D1DA)
        label(shortcut == nil ? "Start a capture from the menu bar." : "Use the shortcut or the menu bar to start a capture.",
              31, 277, size: 15, color: light)
        label("Drag to select an area, mark it up, then press ⌘C to copy.", 31, 300, size: 15, color: light)
        let note = CGPreflightScreenCaptureAccess() ? "Screenshots stay on your Mac until you share them."
            : "macOS will ask for screen access on your first capture."
        label(note, bounds.midX, 410, size: 12.5, color: NSColor(rgb: 0xA4B2BF), center: true)
    }
}

// Events delivered directly to the welcome window can bypass the global hot key.
@MainActor final class WelcomeWindow: NSWindow {
    var captureShortcut: Shortcut?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let captureShortcut, let welcome = contentView as? Welcome {
            let pressed = event.modifierFlags.intersection([.command, .shift, .option, .control])
            if event.keyCode == captureShortcut.code && pressed == captureShortcut.flags {
                if !event.isARepeat { welcome.capture?() }
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}
