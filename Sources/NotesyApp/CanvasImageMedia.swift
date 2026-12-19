import AppKit

/// Pictures dropped on a canvas card belong to the library, not to the folder
/// they came from.
///
/// A card used to remember only the path of the file it was given, so moving
/// that file — or dropping a screenshot from the Desktop that was later
/// deleted — left a blank card behind. These helpers encode the picture once,
/// store it beside the drawings, and hand the card a name. `DrawingMedia` then
/// embeds the bytes in `Notes.nty` with everything else, so one file still
/// holds the whole library.
enum CanvasImageMedia {
    /// Long-edge cap in pixels. Big enough to stay sharp on a Retina display
    /// and large enough to print a card at its drawn size, small enough that a
    /// dozen photos do not turn a note file into a photo album.
    static let maxPixel: CGFloat = 1600

    /// Encodes `image` as PNG (text on a screenshot survives PNG, JPEG does
    /// not) and stores it under a fresh name. Returns the stored name, or nil
    /// when the image could not be encoded.
    static func store(_ image: NSImage, baseName: String = "canvas") -> String? {
        guard let data = pngData(for: image) else { return nil }
        let stem = baseName.isEmpty ? "canvas" : baseName
        let name = "\(sanitizedStem(stem))-\(UUID().uuidString.lowercased()).png"
        return try? DrawingMedia.storePNG(data, name: name)
    }

    /// The stored picture, or nil when the bytes are gone.
    static func image(named name: String) -> NSImage? {
        guard let data = DrawingMedia.data(for: name) else { return nil }
        return NSImage(data: data)
    }

    /// A card's picture: the embedded copy first, then the legacy path it was
    /// made from. The order matters — the asset is the copy that travels.
    static func image(for block: NoteBlock) -> NSImage? {
        if let name = block.assetName, let image = image(named: name) { return image }
        if let url = block.assetURL { return NSImage(contentsOf: url) }
        return nil
    }

    /// Downscales to `maxPixel` on the long edge and returns PNG bytes.
    /// Never enlarges: a small icon keeps its pixels instead of turning into a
    /// blurry 1600 px square.
    static func pngData(for image: NSImage) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxPixel / max(size.width, size.height))
        let target = NSSize(width: max(1, (size.width * scale).rounded()),
                            height: max(1, (size.height * scale).rounded()))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: Int(target.width),
                                         pixelsHigh: Int(target.height),
                                         bitsPerSample: 8,
                                         samplesPerPixel: 4,
                                         hasAlpha: true,
                                         isPlanar: false,
                                         colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0,
                                         bitsPerPixel: 0) else { return nil }
        rep.size = target
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: target),
                   from: NSRect(origin: .zero, size: size),
                   operation: .copy,
                   fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    /// `DrawingMedia` sanitises the whole name; this only keeps the readable
    /// part of it short and free of separators before the UUID.
    private static func sanitizedStem(_ stem: String) -> String {
        let cleaned = stem
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmed = String(cleaned.prefix(40)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return trimmed.isEmpty ? "canvas" : trimmed
    }
}
