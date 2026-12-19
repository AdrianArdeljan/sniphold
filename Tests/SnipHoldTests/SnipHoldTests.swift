import AppKit
import XCTest
@testable import SnipHold

final class SnipHoldTests: XCTestCase {
    let canvas = CGRect(x: 10, y: 20, width: 80, height: 60)

    func testReverseSelectionAndRetinaCrop() {
        let selection = CGRect(between: CGPoint(x: 60, y: 50), and: CGPoint(x: 25, y: 30))
        let size = CGSize(width: 160, height: 120)
        XCTAssertEqual(selection.pixels(in: canvas, image: size), CGRect(x: 30, y: 20, width: 70, height: 40))
        XCTAssertEqual(canvas.pixels(in: canvas, image: size), CGRect(origin: .zero, size: size))
        XCTAssertEqual(CGRect(x: 61, y: 43, width: 100, height: 100).pixels(in: canvas, image: size),
                       CGRect(x: 102, y: 46, width: 58, height: 74))
    }

    func testMoveAndResizeAreBounded() {
        let r = CGRect(x: 20, y: 35, width: 45, height: 30)
        XCTAssertEqual(r.shifted(CGPoint(x: -60, y: 300), within: canvas), CGRect(x: 10, y: 50, width: 45, height: 30))
        for h in Handle.allCases {
            for value in [CGFloat(-500), 500] {
                let out = h.resize(r, by: CGPoint(x: value, y: value), within: canvas)
                XCTAssertTrue(canvas.contains(out))
                XCTAssertGreaterThanOrEqual(out.width, 2)
                XCTAssertGreaterThanOrEqual(out.height, 2)
            }
        }
    }

    func testUndoBranch() {
        var stack = History(0)
        stack.commit(1)
        stack.commit(2)
        stack.undo()
        XCTAssertEqual(stack.current, 1)
        stack.redo()
        XCTAssertEqual(stack.current, 2)
        stack.undo()
        stack.commit(3)
        XCTAssertFalse(stack.canRedo)
        stack.undo()
        stack.undo()
        XCTAssertEqual(stack.current, 0)
        XCTAssertFalse(stack.canUndo)
    }

    func testMarkupHitTesting() {
        var line = Mark(tool: .line, ink: Ink(), points: [.zero])
        line.extend(to: CGPoint(x: 100, y: 2), constrain: true)
        XCTAssertEqual(line.end.y, 0, accuracy: 0.001)
        XCTAssertTrue(line.hit(CGPoint(x: 45, y: 2)))
        XCTAssertFalse(line.hit(CGPoint(x: 45, y: 12)))
        let box = Mark(tool: .box, ink: Ink(), points: [.zero, CGPoint(x: 80, y: 60)])
        XCTAssertFalse(box.hit(CGPoint(x: 40, y: 30)))
        XCTAssertTrue(box.hit(CGPoint(x: 0, y: 23)))
    }

    private func fixture() -> Snapshot {
        let c = CGContext(data: nil, width: 160, height: 120, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(NSColor.red.cgColor)
        c.fill(CGRect(x: 0, y: 60, width: 160, height: 60))
        c.setFillColor(NSColor.blue.cgColor)
        c.fill(CGRect(x: 0, y: 0, width: 160, height: 60))
        return Snapshot(image: c.makeImage()!, canvas: canvas)
    }

    func testExportAndCoverOrientation() throws {
        let scene = fixture()
        let crop = CGRect(x: 20, y: 25, width: 40, height: 40)
        let cover = Mark(tool: .redact, ink: Ink(), points: [.init(x: 22,y: 27),.init(x: 32,y: 32)])
        let output = try XCTUnwrap(scene.render(selection: crop, marks: [cover]))
        XCTAssertEqual(output.width, 80)
        XCTAssertEqual(output.height, 80)
        let rep = NSBitmapImageRep(cgImage: output)
        func sample(_ x: Int, _ y: Int) -> NSColor { rep.colorAt(x: x, y: y)!.usingColorSpace(.sRGB)! }
        XCTAssertLessThan(sample(10, 9).redComponent, 0.01)
        XCTAssertLessThan(sample(10, 9).blueComponent, 0.01)
        XCTAssertGreaterThan(sample(10, 9).alphaComponent, 0.99)
        XCTAssertGreaterThan(sample(30, 9).redComponent, 0.95)
        XCTAssertGreaterThan(sample(10, 69).blueComponent, 0.95)
        XCTAssertGreaterThan(sample(10, 49).redComponent, 0.95)
        XCTAssertGreaterThan(sample(10, 50).blueComponent, 0.95)
        for jpeg in [true, false] {
            let data = try Export.encode(output, jpeg: jpeg)
            let image = try XCTUnwrap(NSBitmapImageRep(data: data))
            XCTAssertEqual(image.pixelsWide, 80)
            XCTAssertEqual(image.pixelsHigh, 80)
        }
    }

    @MainActor func testPrivateClipboard() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let image = try XCTUnwrap(fixture().render(selection: canvas, marks: []))
        try Export.copy(image, to: board)
        for type in [NSPasteboard.PasteboardType.png, .tiff] {
            let data = try XCTUnwrap(board.data(forType: type))
            let rep = try XCTUnwrap(NSBitmapImageRep(data: data))
            XCTAssertEqual(rep.pixelsWide, 160)
            XCTAssertEqual(rep.pixelsHigh, 120)
        }
    }
}

extension SnipHoldTests {
    func testArrowheadIsSelectableOutsideTheShaft() {
        let arrow = Mark(tool: .arrow, ink: Ink(weight: 3), points: [.zero, CGPoint(x: 120, y: 0)])
        XCTAssertTrue(arrow.hit(CGPoint(x: 81, y: 14)))
        XCTAssertFalse(arrow.hit(CGPoint(x: 40, y: 14)))
    }

    func testTinyImageStaysInsideCanvasWhenResized() {
        for size in [CGSize(width: 1, height: 64), CGSize(width: 100, height: 0.75)] {
            let thin = CGRect(origin: canvas.origin, size: size)
            for h in Handle.allCases {
                let rect = h.resize(thin, by: CGPoint(x: 40, y: 40), within: thin)
                XCTAssertTrue(thin.contains(rect), "\(h) exceeded \(thin)")
                XCTAssertFalse(rect.isEmpty)
            }
        }
    }

    @MainActor func testCoverEdgesAndCropDoNotLeakSourcePixels() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let cover = Mark(tool: .redact, ink: Ink(), points: [.init(x: 21, y: 29), .init(x: 13, y: 23)])
        let crop = CGRect(x: 11, y: 21, width: 25, height: 20)
        for scale: CGFloat in [1, 1.25, 2, 2.5] {
            let size = CGSize(width: canvas.width * scale, height: canvas.height * scale)
            let area = crop.pixels(in: canvas, image: size)
            let hidden = CGRect(x: 3 * scale, y: 3 * scale, width: 8 * scale, height: 6 * scale).integral
            func render(_ color: NSColor, covered: Bool) throws -> CGImage {
                let context = try XCTUnwrap(CGContext(data: nil, width: Int(size.width), height: Int(size.height),
                    bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.translateBy(x: 0, y: size.height)
                context.scaleBy(x: 1, y: -1)
                context.setFillColor(color.cgColor)
                context.fill(CGRect(origin: .zero, size: size))
                context.setFillColor(NSColor.white.cgColor)
                context.fill(area)
                context.setFillColor(color.cgColor)
                context.fill(hidden)
                let scene = Snapshot(image: try XCTUnwrap(context.makeImage()), canvas: canvas)
                return try XCTUnwrap(scene.render(selection: crop, marks: covered ? [cover] : []))
            }
            let red = try render(.red, covered: true)
            let green = try render(.green, covered: true)
            XCTAssertNotEqual(try Export.encode(render(.red, covered: false)), try Export.encode(render(.green, covered: false)))
            for jpeg in [false, true] {
                XCTAssertEqual(try Export.encode(red, jpeg: jpeg), try Export.encode(green, jpeg: jpeg), "scale \(scale)")
            }
            try Export.copy(red, to: board)
            let png = try XCTUnwrap(board.data(forType: .png))
            let tiff = try XCTUnwrap(board.data(forType: .tiff))
            try Export.copy(green, to: board)
            XCTAssertEqual(png, board.data(forType: .png), "scale \(scale)")
            XCTAssertEqual(tiff, board.data(forType: .tiff), "scale \(scale)")
        }
    }

    func testCoverIncludesPartiallyIntersectedSourcePixel() throws {
        let scale: CGFloat = 1.4999
        let scene = Snapshot(image: fixture().image, canvas: CGRect(x: 0, y: 0, width: 160 / scale, height: 120 / scale))
        let mark = Mark(tool: .redact, ink: Ink(), points: [.init(x: 2, y: 2), .init(x: 11, y: 8)])
        let output = try XCTUnwrap(scene.render(selection: scene.canvas, marks: [mark]))
        let pixels = NSBitmapImageRep(cgImage: output)
        for x in 2...16 {
            for y in 2...11 {
                let color = try XCTUnwrap(pixels.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                XCTAssertLessThan(color.redComponent, 0.01, "pixel (\(x), \(y))")
                XCTAssertGreaterThan(color.alphaComponent, 0.99)
            }
        }
        XCTAssertGreaterThan(try XCTUnwrap(pixels.colorAt(x: 1, y: 2)?.usingColorSpace(.sRGB)).redComponent, 0.99)
    }

    func testDraggingBesideCoverDoesNotGrabIt() {
        let mark = Mark(tool: .redact, ink: Ink(), points: [.init(x: 10, y: 10), .init(x: 75, y: 30)])
        XCTAssertTrue(mark.hit(.init(x: 11, y: 15)))
        XCTAssertFalse(mark.hit(.init(x: 9, y: 15)))
    }
}
