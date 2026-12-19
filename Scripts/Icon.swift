import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
func rgb(_ value: Int) -> CGColor {
    NSColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: 1).cgColor
}
func render(_ size: Int) -> CGImage {
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: CGFloat(size)/1024, y: CGFloat(size)/1024)
    let tile = CGPath(roundedRect: CGRect(x: 92, y: 92, width: 840, height: 840), cornerWidth: 189,
                      cornerHeight: 189, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -15), blur: 27, color: NSColor.black.withAlphaComponent(0.32).cgColor)
    c.addPath(tile)
    c.fillPath()
    c.restoreGState()
    c.addPath(tile)
    c.clip()
    let gradient = CGGradient(colorsSpace: space, colors: [rgb(0x344762),rgb(0x1A283E),rgb(0x0A1425)] as CFArray, locations: nil)!
    c.drawLinearGradient(gradient, start: CGPoint(x: 380,y: 945), end: CGPoint(x: 600,y: 80), options: [])
    c.addPath(tile)
    c.setLineWidth(10)
    c.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
    c.strokePath()
    c.translateBy(x: 512, y: 512)
    c.setLineCap(.round)
    c.setLineWidth(67)
    c.setStrokeColor(rgb(0x68FAD3))
    for _ in 0..<4 {
        c.move(to: CGPoint(x: -260,y: 113))
        c.addLine(to: CGPoint(x: -260,y: 187))
        c.addCurve(to: CGPoint(x: -187, y: 260), control1: CGPoint(x: -260,y: 229), control2: CGPoint(x: -229,y: 260))
        c.addLine(to: CGPoint(x: -113,y: 260))
        c.strokePath()
        c.rotate(by: .pi/2)
    }
    c.rotate(by: -.pi/4)
    let pin = CGMutablePath()
    pin.move(to: CGPoint(x: 0,y: -201))
    for (x,y) in [(-11,-172),(-18,-55),(-130,-55),(-118,-32),(-72,5),(-66,121),(-95,141),(-95,163),
                  (95,163),(95,141),(66,121),(72,5),(118,-32),(130,-55),(18,-55),(11,-172)] {
        pin.addLine(to: CGPoint(x:x,y:y))
    }
    pin.closeSubpath()
    c.addPath(pin)
    c.setFillColor(rgb(0xFFFFFF))
    c.setStrokeColor(rgb(0xFFFFFF))
    c.setLineWidth(16)
    c.setLineJoin(.round)
    c.drawPath(using: .fillStroke)
    return c.makeImage()!
}
for points in [16,32,128,256,512] {
    for scale in [1,2] {
        let file = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let rep = NSBitmapImageRep(cgImage: render(points * scale))
        try rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(file))
    }
}
