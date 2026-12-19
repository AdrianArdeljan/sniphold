import Foundation
import CoreGraphics

extension CGFloat {
    func clamped(_ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        Swift.min(Swift.max(self, lower), Swift.max(lower, upper))
    }
}

extension CGPoint {
    func bounded(by box: CGRect) -> CGPoint {
        CGPoint(x: x.clamped(box.minX, box.maxX), y: y.clamped(box.minY, box.maxY))
    }

    func offset(_ delta: CGPoint) -> CGPoint { CGPoint(x: x + delta.x, y: y + delta.y) }
    func minus(_ other: CGPoint) -> CGPoint { CGPoint(x: x - other.x, y: y - other.y) }
    func distance(to other: CGPoint) -> CGFloat { hypot(x - other.x, y - other.y) }
}

extension CGRect {
    init(between a: CGPoint, and b: CGPoint) {
        self.init(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
    }

    func shifted(_ delta: CGPoint, within box: CGRect) -> CGRect {
        CGRect(x: (minX + delta.x).clamped(box.minX, box.maxX - width),
               y: (minY + delta.y).clamped(box.minY, box.maxY - height),
               width: width, height: height)
    }

    // Both spaces have a top-left origin. Round shared edges exactly once.
    func pixels(in canvas: CGRect, image: CGSize) -> CGRect {
        let clipped = intersection(canvas)
        guard !clipped.isNull, !canvas.isEmpty else { return .zero }
        func x(_ v: CGFloat) -> CGFloat { ((v - canvas.minX) * image.width / canvas.width).rounded() }
        func y(_ v: CGFloat) -> CGFloat { ((v - canvas.minY) * image.height / canvas.height).rounded() }
        return CGRect(x: x(clipped.minX), y: y(clipped.minY),
                      width: x(clipped.maxX) - x(clipped.minX), height: y(clipped.maxY) - y(clipped.minY))
    }
}

enum Handle: CaseIterable {
    case topLeft, topRight, bottomLeft, bottomRight, top, right, bottom, left

    var x: Int {
        switch self {
        case .left, .topLeft, .bottomLeft: return -1
        case .right, .topRight, .bottomRight: return 1
        default: return 0
        }
    }
    var y: Int {
        switch self {
        case .top, .topLeft, .topRight: return -1
        case .bottom, .bottomLeft, .bottomRight: return 1
        default: return 0
        }
    }
    func position(in r: CGRect) -> CGPoint {
        CGPoint(x: r.midX + CGFloat(x) * r.width / 2, y: r.midY + CGFloat(y) * r.height / 2)
    }
    func resize(_ r: CGRect, by delta: CGPoint, within canvas: CGRect) -> CGRect {
        let minWidth = min(2, canvas.width), minHeight = min(2, canvas.height)
        let a = x < 0 ? (r.minX + delta.x).clamped(canvas.minX, r.maxX - minWidth) : r.minX
        let b = x > 0 ? (r.maxX + delta.x).clamped(r.minX + minWidth, canvas.maxX) : r.maxX
        let c = y < 0 ? (r.minY + delta.y).clamped(canvas.minY, r.maxY - minHeight) : r.minY
        let d = y > 0 ? (r.maxY + delta.y).clamped(r.minY + minHeight, canvas.maxY) : r.maxY
        return CGRect(x: a, y: c, width: b - a, height: d - c)
    }
}

struct History<Value> {
    private(set) var current: Value
    private var past: [Value] = []
    private var future: [Value] = []
    init(_ initial: Value) { current = initial }
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    mutating func commit(_ value: Value) {
        if past.count == 100 { past.removeFirst() }
        past.append(current)
        future.removeAll()
        current = value
    }
    mutating func undo() {
        guard let value = past.popLast() else { return }
        future.append(current)
        current = value
    }
    mutating func redo() {
        guard let value = future.popLast() else { return }
        past.append(current)
        current = value
    }
}
