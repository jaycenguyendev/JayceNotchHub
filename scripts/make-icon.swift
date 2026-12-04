// Renders the app icon to a 1024×1024 PNG.
// Usage: swift scripts/make-icon.swift <output.png>
import AppKit
import CoreGraphics

let size: CGFloat = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon-1024.png"

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8,
                          bytesPerRow: 0, space: space,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError() }

// CoreGraphics is bottom-left origin; flip so the drawing reads top-down.
ctx.translateBy(x: 0, y: size)
ctx.scaleBy(x: 1, y: -1)

// macOS icon grid: 824pt body centered on the 1024 canvas.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)

// Drop shadow under the body.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 18), blur: 40, color: color(0x000000, 0.45))
ctx.addPath(bodyPath)
ctx.setFillColor(color(0x10121A))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(bodyPath)
ctx.clip()

// Base: deep navy fading to near-black.
let base = CGGradient(colorsSpace: space, colors: [color(0x23283D), color(0x0B0C12)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(base, start: CGPoint(x: 512, y: body.minY), end: CGPoint(x: 512, y: body.maxY), options: [])

// Warm glow spilling from under the notch.
let glow = CGGradient(colorsSpace: space,
                      colors: [color(0xFF7A5C, 0.85), color(0xFF5C85, 0.35), color(0xFF5C85, 0)] as CFArray,
                      locations: [0, 0.45, 1])!
ctx.saveGState()
ctx.translateBy(x: 512, y: 330)
ctx.scaleBy(x: 1.55, y: 1)
ctx.drawRadialGradient(glow, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 250, options: [])
ctx.restoreGState()

// Faint cool light at the bottom for depth.
let cool = CGGradient(colorsSpace: space, colors: [color(0x5B6CFF, 0.22), color(0x5B6CFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(cool, startCenter: CGPoint(x: 512, y: 980), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 980), endRadius: 420, options: [])

// Subtle top sheen across the body.
let sheen = CGGradient(colorsSpace: space, colors: [color(0xFFFFFF, 0.10), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(sheen, start: CGPoint(x: 512, y: body.minY), end: CGPoint(x: 512, y: body.minY + 360), options: [])

// The notch: hangs from the top edge, top corners flare outward.
let notchWidth: CGFloat = 430
let notchHeight: CGFloat = 150
let flare: CGFloat = 34
let radius: CGFloat = 70
let left = 512 - notchWidth / 2
let right = 512 + notchWidth / 2
let top = body.minY
let bottom = top + notchHeight
let notch = CGMutablePath()
notch.move(to: CGPoint(x: left - flare, y: top))
notch.addQuadCurve(to: CGPoint(x: left, y: top + flare), control: CGPoint(x: left, y: top))
notch.addLine(to: CGPoint(x: left, y: bottom - radius))
notch.addQuadCurve(to: CGPoint(x: left + radius, y: bottom), control: CGPoint(x: left, y: bottom))
notch.addLine(to: CGPoint(x: right - radius, y: bottom))
notch.addQuadCurve(to: CGPoint(x: right, y: bottom - radius), control: CGPoint(x: right, y: bottom))
notch.addLine(to: CGPoint(x: right, y: top + flare))
notch.addQuadCurve(to: CGPoint(x: right + flare, y: top), control: CGPoint(x: right, y: top))
notch.closeSubpath()

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 14), blur: 30, color: color(0x000000, 0.6))
ctx.addPath(notch)
ctx.setFillColor(color(0x000000))
ctx.fillPath()
ctx.restoreGState()

// Live activity inside the notch: a green "done" dot and equalizer bars.
let midY = top + notchHeight * 0.56
ctx.setFillColor(color(0x34D27B))
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 18, color: color(0x34D27B, 0.9))
ctx.fillEllipse(in: CGRect(x: left + 58, y: midY - 24, width: 48, height: 48))
ctx.restoreGState()

let bars: [CGFloat] = [0.55, 1.0, 0.7, 0.85]
let barWidth: CGFloat = 16
let barGap: CGFloat = 12
let barMaxHeight: CGFloat = 70
var barX = right - 58 - (barWidth * 4 + barGap * 3)
let barGradient = CGGradient(colorsSpace: space, colors: [color(0xFFA24A), color(0xFF5C85)] as CFArray, locations: [0, 1])!
for level in bars {
    let h = barMaxHeight * level
    let rect = CGRect(x: barX, y: midY - h / 2, width: barWidth, height: h)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
    ctx.clip()
    ctx.drawLinearGradient(barGradient, start: CGPoint(x: rect.midX, y: rect.minY),
                           end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
    ctx.restoreGState()
    barX += barWidth + barGap
}

ctx.restoreGState()

// Hairline edge to separate the body from dark wallpapers.
ctx.addPath(bodyPath)
ctx.setStrokeColor(color(0xFFFFFF, 0.08))
ctx.setLineWidth(2)
ctx.strokePath()

guard let image = ctx.makeImage(),
      let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { fatalError() }
try! data.write(to: URL(fileURLWithPath: output))
print("Wrote \(output)")
