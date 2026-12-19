import AppKit
import ImageIO
import UniformTypeIdentifiers

enum Export {
    static func encode(_ image: CGImage, jpeg: Bool = false) throws -> Data {
        let data = NSMutableData()
        let type: UTType = jpeg ? .jpeg : .png
        guard let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
            throw CaptureError.render
        }
        let options = jpeg ? [kCGImageDestinationLossyCompressionQuality: 0.94] as CFDictionary : nil
        CGImageDestinationAddImage(destination, image, options)
        guard CGImageDestinationFinalize(destination) else { throw CaptureError.render }
        return data as Data
    }

    @MainActor static func copy(_ image: CGImage, to board: NSPasteboard = .general) throws {
        let item = NSPasteboardItem()
        guard item.setData(try encode(image), forType: .png) else { throw CaptureError.clipboard }
        if let tiff = NSBitmapImageRep(cgImage: image).tiffRepresentation { item.setData(tiff, forType: .tiff) }
        board.clearContents()
        guard board.writeObjects([item]) else { throw CaptureError.clipboard }
    }

    @MainActor @discardableResult
    static func save(_ image: CGImage, jpeg: Bool = false) throws -> Bool {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [jpeg ? .jpeg : .png]
        panel.canCreateDirectories = true
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        panel.nameFieldStringValue = "SnipHold \(formatter.string(from: Date())).\(jpeg ? "jpg" : "png")"
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        try encode(image, jpeg: jpeg).write(to: url, options: .atomic)
        return true
    }

    @MainActor static func printImage(_ image: CGImage) -> Bool {
        let view = NSImageView(image: NSImage(cgImage: image, size: .zero))
        view.frame = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        view.imageScaling = .scaleProportionallyUpOrDown
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.horizontalPagination = .fit
        info.verticalPagination = .fit
        info.isHorizontallyCentered = true
        info.isVerticallyCentered = true
        return NSPrintOperation(view: view, printInfo: info).run()
    }
}

@MainActor final class PinnedImage: NSImageView {
    private let original: CGImage
    private let initial: CGSize
    private var zoom: CGFloat = 1
    private let panel: NSPanel
    var onClose: (() -> Void)?

    init(image: CGImage, screen: NSScreen) {
        original = image
        let frame = screen.visibleFrame
        let scale = min(1 / screen.backingScaleFactor, frame.width * 0.45 / CGFloat(image.width),
                        frame.height * 0.55 / CGFloat(image.height))
        initial = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        let rect = CGRect(x: frame.midX - initial.width / 2, y: frame.midY - initial.height / 2,
                          width: initial.width, height: initial.height)
        panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init(frame: CGRect(origin: .zero, size: rect.size))
        self.image = NSImage(cgImage: image, size: initial)
        imageScaling = .scaleProportionallyUpOrDown
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = self
        toolTip = "Drag to move, scroll to zoom, right-click for actions, double-click to close"
        panel.orderFrontRegardless()
    }
    required init?(coder: NSCoder) { fatalError() }

    @objc func dismiss() {
        panel.orderOut(nil)
        panel.contentView = nil
        panel.close()
        onClose?()
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 { dismiss() }
        else { panel.performDrag(with: event) }
    }
    override func scrollWheel(with event: NSEvent) {
        guard let screen = panel.screen else { return }
        let bounds = screen.visibleFrame
        let maxZoom = min(bounds.width / initial.width, bounds.height / initial.height, 12)
        zoom = (zoom * exp(event.scrollingDeltaY * 0.012)).clamped(0.18, maxZoom)
        let size = CGSize(width: initial.width * zoom, height: initial.height * zoom)
        var frame = CGRect(x: panel.frame.midX - size.width / 2, y: panel.frame.midY - size.height / 2,
                           width: size.width, height: size.height)
        frame = frame.shifted(.zero, within: bounds)
        panel.setFrame(frame, display: true)
    }
    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        for (title, selector) in [("Copy", #selector(copyImage)), ("Save PNG…", #selector(saveImage)), ("Close Pin", #selector(dismiss))] {
            menu.addItem(withTitle: title, action: selector, keyEquivalent: "").target = self
        }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
    @objc private func copyImage() {
        do { try Export.copy(original) } catch { NSApp.presentError(error) }
    }
    @objc private func saveImage() {
        NSApp.activate(ignoringOtherApps: true)
        do { try Export.save(original) } catch { NSApp.presentError(error) }
    }
}
