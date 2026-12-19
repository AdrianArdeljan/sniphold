import AppKit

extension NSColor {
    convenience init(rgb: Int, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                  blue: CGFloat(rgb & 255) / 255, alpha: alpha)
    }

    static let seafoam = NSColor(rgb: 0x64F2CE)
    static let graphite = NSColor(rgb: 0x151C24)
}

enum Tool: Int, CaseIterable {
    case move, pen, line, arrow, box, oval, marker, text, number, redact

    var info: (symbol: String, name: String, key: String) {
        switch self {
        case .move: return ("cursorarrow", "Move selection or markup", "v")
        case .pen: return ("pencil.tip", "Pen", "p")
        case .line: return ("line.diagonal", "Line", "l")
        case .arrow: return ("arrow.up.right", "Arrow", "a")
        case .box: return ("rectangle", "Rectangle", "r")
        case .oval: return ("circle", "Ellipse", "o")
        case .marker: return ("highlighter", "Highlighter", "h")
        case .text: return ("textformat", "Text", "t")
        case .number: return ("1.circle", "Number", "n")
        case .redact: return ("rectangle.fill", "Cover in black", "b")
        }
    }
}

struct Ink {
    static let palette = [
        ("Coral", 0xFF414E), ("Orange", 0xFF8A27), ("Lemon", 0xFFDF36),
        ("Mint", 0x19E6A7), ("Blue", 0x248AFF), ("Violet", 0x955BFF),
        ("White", 0xFFFFFF), ("Black", 0x000000)
    ]
    static let widths: [CGFloat] = [2, 4, 7, 11]
    var hue = 0
    var weight = 1
    var width: CGFloat { Self.widths[weight] }
    var color: NSColor { NSColor(rgb: Self.palette[hue].1) }
    var font: NSFont { .systemFont(ofSize: 12 + width * 2.5, weight: .semibold) }
    static func load() -> Self {
        let defaults = UserDefaults.standard
        let h = defaults.integer(forKey: "inkHue")
        let w = defaults.object(forKey: "inkWidth") as? Int ?? 1
        return Ink(hue: palette.indices.contains(h) ? h : 0, weight: widths.indices.contains(w) ? w : 1)
    }
    func remember() {
        UserDefaults.standard.set(hue, forKey: "inkHue")
        UserDefaults.standard.set(weight, forKey: "inkWidth")
    }
}

struct Mark {
    let tool: Tool
    let ink: Ink
    var points: [CGPoint]
    var text = ""
    var start: CGPoint { points[0] }
    var end: CGPoint { points.last! }
    var rect: CGRect { CGRect(between: start, and: end) }
    var radius: CGFloat { 10 + 1.4 * ink.width }
    var textAttributes: [NSAttributedString.Key: Any] { [.font: ink.font, .foregroundColor: ink.color] }
    private var arrowHeadLength: CGFloat { min(start.distance(to: end) * 0.65, ink.width * 3.4 + 6) }
    private var arrowHead: CGPath {
        let head = arrowHeadLength
        let transform = CGAffineTransform(translationX: end.x, y: end.y)
            .rotated(by: atan2(end.y - start.y, end.x - start.x))
        let path = CGMutablePath()
        path.addLines(between: [.zero, CGPoint(x: -head, y: -head * 0.47), CGPoint(x: -head * 0.76, y: 0),
                                CGPoint(x: -head, y: head * 0.47)], transform: transform)
        path.closeSubpath()
        return path
    }
    var bounds: CGRect {
        switch tool {
        case .arrow: return rect.union(arrowHead.boundingBoxOfPath)
        case .text: return CGRect(origin: start, size: (text as NSString).size(withAttributes: textAttributes))
        case .number: return CGRect(origin: start, size: .zero).insetBy(dx: -radius, dy: -radius)
        case .pen, .marker:
            let margin = tool == .marker ? ink.width * 2.5 : ink.width / 2
            return points.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }
                .insetBy(dx: -margin, dy: -margin)
        default: return rect
        }
    }
    func translated(_ delta: CGPoint) -> Self {
        var result = self
        result.points = points.map { $0.offset(delta) }
        return result
    }
    mutating func extend(to point: CGPoint, constrain: Bool) {
        if tool == .pen || tool == .marker {
            if point.distance(to: end) >= 0.6 { points.append(point) }
            return
        }
        var target = point
        if constrain {
            let d = point.minus(start)
            if tool == .line || tool == .arrow {
                let unit = CGFloat.pi / 4
                let angle = (atan2(d.y, d.x) / unit).rounded() * unit
                let length = point.distance(to: start)
                target = start.offset(CGPoint(x: cos(angle) * length, y: sin(angle) * length))
            } else {
                let side = max(abs(d.x), abs(d.y))
                target = start.offset(CGPoint(x: d.x < 0 ? -side : side, y: d.y < 0 ? -side : side))
            }
        }
        points = [start, target]
    }
    func hit(_ p: CGPoint) -> Bool {
        let margin = max(5, ink.width * 0.75)
        guard bounds.insetBy(dx: -margin, dy: -margin).contains(p) else { return false }
        switch tool {
        case .redact: return rect.integral.contains(p)
        case .arrow where arrowHead.contains(p): return true
        case .box: return !rect.insetBy(dx: margin, dy: margin).contains(p)
        case .oval:
            return CGPath(ellipseIn: rect.insetBy(dx: -margin, dy: -margin), transform: nil).contains(p)
                && (min(rect.width, rect.height) <= 2 * margin ||
                    !CGPath(ellipseIn: rect.insetBy(dx: margin, dy: margin), transform: nil).contains(p))
        case .line, .arrow, .pen, .marker:
            let path = CGMutablePath()
            path.addLines(between: points)
            let w = tool == .marker ? ink.width * 5 : ink.width
            return points.count == 1 || path.copy(strokingWithWidth: w + 8, lineCap: .round, lineJoin: .round, miterLimit: 1).contains(p)
        default: return true
        }
    }

    func draw(in c: CGContext) {
        c.saveGState()
        defer { c.restoreGState() }
        let width = ink.width
        let color = ink.color.cgColor
        c.setStrokeColor(color)
        c.setFillColor(color)
        c.setLineWidth(width)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        switch tool {
        case .move: break
        case .pen, .marker, .line:
            let w = tool == .marker ? width * 5 : width
            c.setLineWidth(w)
            if tool == .marker { c.setAlpha(0.38) }
            if points.count == 1 {
                c.fillEllipse(in: CGRect(origin: start, size: .zero).insetBy(dx: -w / 2, dy: -w / 2))
            } else {
                c.addLines(between: points)
                c.strokePath()
            }
        case .arrow:
            let length = start.distance(to: end)
            guard length > 0.1 else { break }
            let inset = arrowHeadLength * 0.65 / length
            c.move(to: start)
            c.addLine(to: CGPoint(x: end.x + (start.x - end.x) * inset, y: end.y + (start.y - end.y) * inset))
            c.strokePath()
            c.addPath(arrowHead)
            c.fillPath()
        case .box: c.stroke(rect)
        case .oval: c.strokeEllipse(in: rect)
        case .redact:
            c.setShouldAntialias(false)
            c.setFillColor(NSColor.black.cgColor)
            // Rounding points alone can leave a sliver of the original at fractional image scales.
            let pixels = c.convertToDeviceSpace(rect.integral).integral
            c.fill(c.convertToUserSpace(pixels))
        case .text:
            c.setShadow(offset: .zero, blur: 2, color: NSColor.black.withAlphaComponent(0.45).cgColor)
            (text as NSString).draw(at: start, withAttributes: textAttributes)
        case .number:
            c.fillEllipse(in: bounds)
            c.setLineWidth(1.5)
            c.setStrokeColor(NSColor.white.cgColor)
            c.strokeEllipse(in: bounds)
            let foreground: NSColor = [1, 2, 3, 6].contains(ink.hue) ? .black : .white
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: radius * (text.count > 2 ? 0.76 : 1.04), weight: .bold),
                .foregroundColor: foreground
            ]
            let size = (text as NSString).size(withAttributes: attributes)
            (text as NSString).draw(at: CGPoint(x: start.x - size.width / 2, y: start.y - size.height / 2), withAttributes: attributes)
        }
    }
}

struct Snapshot {
    let image: CGImage
    let canvas: CGRect
    var size: CGSize { CGSize(width: image.width, height: image.height) }
    func pixels(_ rect: CGRect) -> CGRect { rect.pixels(in: canvas, image: size) }

    func render(selection: CGRect, marks: [Mark]) -> CGImage? {
        let crop = pixels(selection)
        guard !crop.isEmpty, let base = image.cropping(to: crop) else { return nil }
        if marks.isEmpty { return base }
        guard let c = CGContext(data: nil, width: base.width, height: base.height, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.draw(base, in: CGRect(origin: .zero, size: crop.size))
        // AppKit's editor is flipped. Recreate that transform in the cropped bitmap.
        c.translateBy(x: -crop.minX, y: crop.maxY)
        c.scaleBy(x: size.width / canvas.width, y: -size.height / canvas.height)
        c.translateBy(x: -canvas.minX, y: -canvas.minY)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        marks.forEach { $0.draw(in: c) }
        NSGraphicsContext.restoreGraphicsState()
        return c.makeImage()
    }
}
