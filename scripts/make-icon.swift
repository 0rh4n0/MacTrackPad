// Renders the app icon as an .iconset and converts it to .icns.
// Usage: swift scripts/make-icon.swift <output.icns> [preview.png]
import AppKit

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func glow(_ ctx: CGContext, _ center: CGPoint, _ radius: CGFloat, _ hex: UInt32, _ alpha: CGFloat) {
    let g = CGGradient(colorsSpace: nil, colors: [color(hex, alpha), color(hex, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
}

/// Draws the icon on a 1024-point canvas (Big Sur grid: 824pt rounded square, 100pt margin).
func drawIcon(_ ctx: CGContext) {
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.45))
    ctx.addPath(tilePath); ctx.setFillColor(color(0x10131C)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tilePath); ctx.clip()
    let bg = CGGradient(colorsSpace: nil, colors: [color(0x2A3042), color(0x0C0E15)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    glow(ctx, CGPoint(x: 512, y: 560), 420, 0x5B6CFF, 0.18)

    // Trackpad surface.
    let pad = CGRect(x: 212, y: 302, width: 600, height: 420)
    let padPath = CGPath(roundedRect: pad, cornerWidth: 44, cornerHeight: 44, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: color(0x000000, 0.6))
    ctx.addPath(padPath); ctx.setFillColor(color(0x23293A)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(padPath); ctx.clip()
    let surface = CGGradient(colorsSpace: nil, colors: [color(0x3A4258), color(0x1E2333)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(surface, start: CGPoint(x: 512, y: pad.maxY), end: CGPoint(x: 512, y: pad.minY), options: [])

    // Edge zones: volume (right), brightness (top), media (bottom).
    let inset: CGFloat = 30, span: CGFloat = 110
    ctx.setBlendMode(.screen)
    ctx.setLineCap(.round)
    for (a, b, hex) in [
        (CGPoint(x: pad.maxX - inset, y: pad.minY + span), CGPoint(x: pad.maxX - inset, y: pad.maxY - span), UInt32(0x34C6FF)),
        (CGPoint(x: pad.minX + span, y: pad.maxY - inset), CGPoint(x: pad.maxX - span, y: pad.maxY - inset), 0x34C6FF),
        (CGPoint(x: pad.minX + span, y: pad.minY + inset), CGPoint(x: pad.maxX - span, y: pad.minY + inset), 0xC77DFF),
    ] {
        for (width, alpha, blur) in [(CGFloat(26), CGFloat(0.35), CGFloat(40)), (10, 1, 18)] {
            ctx.saveGState()
            ctx.setShadow(offset: .zero, blur: blur, color: color(hex, 0.9))
            ctx.setStrokeColor(color(hex, alpha)); ctx.setLineWidth(width)
            ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
            ctx.restoreGState()
        }
    }
    // Corner hot zones.
    for p in [CGPoint(x: pad.minX, y: pad.minY), CGPoint(x: pad.maxX, y: pad.minY),
              CGPoint(x: pad.minX, y: pad.maxY), CGPoint(x: pad.maxX, y: pad.maxY)] {
        glow(ctx, p, 130, 0xFF9F0A, 0.8)
        glow(ctx, p, 55, 0xFFD60A, 0.9)
    }
    ctx.setBlendMode(.normal)
    ctx.restoreGState()

    ctx.addPath(padPath); ctx.setStrokeColor(color(0xFFFFFF, 0.18)); ctx.setLineWidth(3); ctx.strokePath()

    // A finger touching the top-right corner.
    let touch = CGPoint(x: pad.maxX - 46, y: pad.maxY - 46)
    glow(ctx, touch, 70, 0xFFFFFF, 0.55)
    ctx.setFillColor(color(0xFFFFFF, 0.95))
    ctx.fillEllipse(in: CGRect(x: touch.x - 22, y: touch.y - 22, width: 44, height: 44))
    ctx.restoreGState()

    // Hairline highlight on the tile edge.
    ctx.addPath(tilePath); ctx.setStrokeColor(color(0xFFFFFF, 0.12)); ctx.setLineWidth(2); ctx.strokePath()
}

func png(_ pixels: Int) -> Data {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    drawIcon(ctx)
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

let args = CommandLine.arguments
guard args.count >= 2 else { fatalError("usage: make-icon.swift <output.icns> [preview.png]") }
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try png(size).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
    try png(size * 2).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
if args.count > 2 { try png(1024).write(to: URL(fileURLWithPath: args[2])) }
let iconutil = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path, "-o", args[1]])
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
