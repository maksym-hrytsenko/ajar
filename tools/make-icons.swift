// Draws the app icon and the menu bar icons. Usage: swift tools/make-icons.swift (from the repository root)
import AppKit

func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

// MARK: - Menu bar icons, 20x16 pt template PDFs: moon = normal sleep, open eye = awake

func menuIcon(_ name: String, draw: (CGContext) -> Void) {
    var box = CGRect(x: 0, y: 0, width: 20, height: 16)
    let context = CGContext(URL(fileURLWithPath: "Resources/\(name).pdf") as CFURL, mediaBox: &box, nil)!
    context.beginPDFPage(nil)
    context.addPath(rounded(CGRect(x: 0.5, y: 1, width: 19, height: 1.8), 0.9))
    context.fillPath()
    draw(context)
    context.endPDFPage()
    context.closePDF()
}

let screen = CGRect(x: 2.5, y: 4, width: 15, height: 11)

menuIcon("MenuIdle") { context in
    context.setLineWidth(1.3)
    context.addPath(rounded(screen.insetBy(dx: 0.65, dy: 0.65), 1.6))
    context.strokePath()
    let moon = CGPath(ellipseIn: CGRect(x: 7.2, y: 6.7, width: 5.6, height: 5.6), transform: nil)
    let bite = CGPath(ellipseIn: CGRect(x: 9.1, y: 8, width: 5, height: 5), transform: nil)
    context.addPath(moon.subtracting(bite))
    context.fillPath()
}

menuIcon("MenuActive") { context in
    let eye = CGMutablePath()
    eye.move(to: CGPoint(x: 4.6, y: 9.5))
    eye.addQuadCurve(to: CGPoint(x: 15.4, y: 9.5), control: CGPoint(x: 10, y: 16.3))
    eye.addQuadCurve(to: CGPoint(x: 4.6, y: 9.5), control: CGPoint(x: 10, y: 2.7))
    let pupil = CGPath(ellipseIn: CGRect(x: 8.2, y: 7.7, width: 3.6, height: 3.6), transform: nil)
    context.addPath(rounded(screen, 2).subtracting(eye))
    context.addPath(pupil)
    context.fillPath()
}

// MARK: - App icon: a laptop seen from the side, slightly ajar, with light coming out

func drawAppIcon(_ context: CGContext) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: space, components: [
            CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, alpha,
        ])!
    }
    func gradient(_ colors: [CGColor]) -> CGGradient {
        CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
    }
    context.addPath(rounded(CGRect(x: 100, y: 100, width: 824, height: 824), 186))
    context.clip()
    context.drawLinearGradient(
        gradient([color(0x2B3A67), color(0x0E1430)]), start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100),
        options: [])

    let hinge = CGPoint(x: 262, y: 392)
    let angle = CGFloat.pi * 25 / 180
    // Light between the lid and the base.
    context.saveGState()
    context.move(to: hinge)
    context.addLine(to: CGPoint(x: 1100, y: hinge.y + tan(angle) * (1100 - hinge.x)))
    context.addLine(to: CGPoint(x: 1100, y: hinge.y))
    context.closePath()
    context.clip()
    context.drawRadialGradient(
        gradient([color(0xFFE9A8), color(0xFFB938, 0.9), color(0xFF9A1F, 0)]), startCenter: hinge, startRadius: 0,
        endCenter: hinge, endRadius: 690, options: [])
    context.restoreGState()

    context.setFillColor(color(0xF3F5FB))
    context.addPath(rounded(CGRect(x: 232, y: 336, width: 560, height: 56), 28))
    context.fillPath()
    context.translateBy(x: hinge.x, y: hinge.y)
    context.rotate(by: angle)
    context.setFillColor(color(0xCBD3EA))
    context.addPath(rounded(CGRect(x: -22, y: 0, width: 560, height: 44), 22))
    context.fillPath()
}

func png(_ pixels: Int, to path: String) {
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    drawAppIcon(context)
    let data = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: path))
}

let iconset = NSTemporaryDirectory() + "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    png(size, to: "\(iconset)/icon_\(size)x\(size).png")
    png(size * 2, to: "\(iconset)/icon_\(size)x\(size)@2x.png")
}
png(512, to: "branding/icon.png")
let iconutil = try! Process.run(
    URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset, "-o", "Resources/AppIcon.icns"])
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
