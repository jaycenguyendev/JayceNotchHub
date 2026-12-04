import AppKit
import CoreImage
import SwiftUI

enum ArtworkPalette {
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])

    /// Average color of the artwork, pushed bright enough to read on black.
    static func accent(for image: NSImage) -> Color {
        guard let tiff = image.tiffRepresentation,
              let input = CIImage(data: tiff),
              let output = CIFilter(name: "CIAreaAverage", parameters: [
                  kCIInputImageKey: input,
                  kCIInputExtentKey: CIVector(cgRect: input.extent),
              ])?.outputImage else { return .white }

        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(output, toBitmap: &pixel, rowBytes: 4,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: nil)

        let color = NSColor(srgbRed: CGFloat(pixel[0]) / 255,
                            green: CGFloat(pixel[1]) / 255,
                            blue: CGFloat(pixel[2]) / 255,
                            alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)

        if saturation < 0.12 { return Color(white: 0.92) }
        return Color(hue: hue, saturation: min(1, saturation * 1.25 + 0.1), brightness: max(0.82, brightness))
    }
}
