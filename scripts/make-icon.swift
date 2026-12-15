// Draws the app icon (an aluminum knob with a blue glowing base) as a 1024x1024 PNG.
// Usage: swift scripts/make-icon.swift out.png
// scripts/make-icon.sh turns it into scripts/AppIcon.icns.

import AppKit

let size: CGFloat = 1024
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
// Work in top-left coordinates.
ctx.translateBy(x: 0, y: size)
ctx.scaleBy(x: 1, y: -1)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.1) as CFArray,
               locations: stops.map(\.0))!
}

func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGRect {
    CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2)
}

let cx: CGFloat = 512
let metal = gradient([
    (0.00, rgb(0x5c6167)), (0.12, rgb(0xa9afb5)), (0.30, rgb(0xf3f5f7)), (0.42, rgb(0xdfe3e7)),
    (0.60, rgb(0x9da3a9)), (0.82, rgb(0xd9dde1)), (1.00, rgb(0x55595f)),
])

/// Side wall of a cylinder seen from slightly above: a rectangle closed by the lower half of an ellipse.
func cylinderSide(top: CGFloat, bottom: CGFloat, rx: CGFloat, ry: CGFloat, fill: CGGradient) {
    ctx.saveGState()
    let path = CGMutablePath()
    path.addRect(CGRect(x: cx - rx, y: top, width: rx * 2, height: bottom - top))
    path.addEllipse(in: ellipse(cx, bottom, rx, ry))
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(fill, start: CGPoint(x: cx - rx, y: 0), end: CGPoint(x: cx + rx, y: 0), options: [])
    ctx.restoreGState()
}

/// Flat brushed top of a cylinder: radial sheen plus faint concentric machining rings.
func cylinderTop(y: CGFloat, rx: CGFloat, ry: CGFloat, light: UInt32, dark: UInt32) {
    ctx.saveGState()
    ctx.addEllipse(in: ellipse(cx, y, rx, ry))
    ctx.clip()
    ctx.drawRadialGradient(gradient([(0, rgb(light)), (1, rgb(dark))]),
                           startCenter: CGPoint(x: cx - rx * 0.25, y: y - ry * 0.35), startRadius: 0,
                           endCenter: CGPoint(x: cx, y: y), endRadius: rx * 1.05, options: [.drawsAfterEndLocation])
    ctx.setLineWidth(1.2)
    var r: CGFloat = 6
    var i = 0
    while r < rx {
        ctx.setStrokeColor(i % 2 == 0 ? rgb(0xffffff, 0.10) : rgb(0x000000, 0.05))
        ctx.strokeEllipse(in: ellipse(cx, y, r, r * ry / rx))
        r += 5
        i += 1
    }
    ctx.restoreGState()
    ctx.setStrokeColor(rgb(0xffffff, 0.55))
    ctx.setLineWidth(3)
    ctx.strokeEllipse(in: ellipse(cx, y, rx - 1.5, ry - 1.5))
}

// Background: macOS-style rounded square, dark so the blue glow reads.
let bg = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 12), blur: 28, color: rgb(0x000000, 0.35))
ctx.addPath(bg)
ctx.setFillColor(rgb(0x14171d))
ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(bg)
ctx.clip()
ctx.drawLinearGradient(gradient([(0, rgb(0x2a2f38)), (1, rgb(0x0b0d11))]),
                       start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: [])

// Glow from the LED onto the surface below the knob.
ctx.drawRadialGradient(gradient([(0, rgb(0x3aa0ff, 0.55)), (0.5, rgb(0x1f6fff, 0.18)), (1, rgb(0x1f6fff, 0))]),
                       startCenter: CGPoint(x: cx, y: 700), startRadius: 0,
                       endCenter: CGPoint(x: cx, y: 700), endRadius: 420, options: [])
ctx.restoreGState()

// Geometry, top to bottom.
let topY: CGFloat = 300, capRX: CGFloat = 245, capRY: CGFloat = 64, capBottomY: CGFloat = 420
let neckRX: CGFloat = 212, neckRY: CGFloat = 56, neckY: CGFloat = 525
let baseTopY: CGFloat = 545, baseRX: CGFloat = 295, baseRY: CGFloat = 78
let baseBottomY: CGFloat = 640
let ledBottomY: CGFloat = 672

// LED ring under the base.
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 40, color: rgb(0x4fb3ff, 0.9))
cylinderSide(top: baseBottomY, bottom: ledBottomY, rx: baseRX - 4, ry: baseRY - 2,
             fill: gradient([(0, rgb(0x1a5fd6)), (0.35, rgb(0x8fd3ff)), (0.5, rgb(0xc9ecff)),
                             (0.7, rgb(0x5bb4ff)), (1, rgb(0x1a5fd6))]))
ctx.restoreGState()

// Base.
cylinderSide(top: baseTopY, bottom: baseBottomY, rx: baseRX, ry: baseRY, fill: metal)
cylinderTop(y: baseTopY, rx: baseRX, ry: baseRY, light: 0xf4f6f8, dark: 0x9ea4aa)

// Shadow the cap casts on the base.
ctx.saveGState()
ctx.addEllipse(in: ellipse(cx, baseTopY, baseRX, baseRY))
ctx.clip()
// Squash the circular gradient into an ellipse matching the neck's footprint.
ctx.translateBy(x: cx, y: neckY + 6)
ctx.scaleBy(x: 1, y: neckRY / neckRX)
ctx.drawRadialGradient(gradient([(0, rgb(0x000000, 0.45)), (1, rgb(0x000000, 0))]),
                       startCenter: .zero, startRadius: neckRX * 0.98,
                       endCenter: .zero, endRadius: neckRX * 1.3, options: [.drawsBeforeStartLocation])
ctx.restoreGState()

// Cap: a waist (neck) and a wider top, like the real knob's profile.
cylinderSide(top: capBottomY - 10, bottom: neckY, rx: neckRX, ry: neckRY, fill: metal)
cylinderSide(top: topY, bottom: capBottomY, rx: capRX, ry: capRY, fill: metal)
cylinderTop(y: topY, rx: capRX, ry: capRY, light: 0xfafbfc, dark: 0xb3b9bf)

let image = NSBitmapImageRep(cgImage: ctx.makeImage()!)
let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png")
try! image.representation(using: .png, properties: [:])!.write(to: out)
print("Wrote \(out.path)")
