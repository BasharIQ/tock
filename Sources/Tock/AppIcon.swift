import AppKit

/// Loads the Tock logo (Sources/Tock/Resources/logo.png, copied from the
/// repo-root logo.png) and vends it sized for each surface that needs it:
/// the application icon and the menu bar (tray) icon.
enum AppIcon {
    /// Full-resolution logo, or nil if the resource is missing.
    /// Tries the bundled app first (build/Tock.app via scripts/build_app.sh),
    /// then the SwiftPM resource bundle (swift run / tests).
    static var logo: NSImage? {
        if let url = Bundle.main.url(forResource: "logo", withExtension: "png"),
           let image = NSImage(contentsOf: url)
        {
            return image
        }
        #if SWIFT_PACKAGE
            if let url = Bundle.module.url(forResource: "logo", withExtension: "png"),
               let image = NSImage(contentsOf: url)
            {
                return image
            }
        #endif
        return nil
    }

    /// Menu bar icon: logo scaled to the ~18pt status-item height.
    /// Keep the full-color artwork: this logo contains opaque interior details
    /// that would collapse into a solid silhouette if treated as a template.
    static func statusImage() -> NSImage? {
        guard let logo = logo else { return nil }
        let height: CGFloat = 18
        let sourceRect = visibleBounds(of: logo)
        let ratio = sourceRect.width > 0 ? sourceRect.height / sourceRect.width : 1
        let image = NSImage(size: NSSize(width: height / max(ratio, 0.01), height: height))
        image.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        logo.draw(in: NSRect(origin: .zero, size: image.size),
                  from: sourceRect,
                  operation: .sourceOver,
                  fraction: 1.0)
        image.unlockFocus()
        image.isTemplate = false
        return image
    }

    /// Finds the non-transparent artwork bounds so a padded marketing icon can
    /// still occupy the full, very small menu-bar image area.
    private static func visibleBounds(of image: NSImage) -> NSRect {
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            return NSRect(origin: .zero, size: image.size)
        }

        let width = cgImage.width
        let height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return NSRect(origin: .zero, size: image.size)
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] > 8 {
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }

        guard maxX >= minX, maxY >= minY else {
            return NSRect(origin: .zero, size: image.size)
        }
        let padding = 2
        let x = max(0, minX - padding)
        let y = max(0, minY - padding)
        let right = min(width, maxX + padding + 1)
        let top = min(height, maxY + padding + 1)
        return NSRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(right - x), height: CGFloat(top - y))
    }
}
