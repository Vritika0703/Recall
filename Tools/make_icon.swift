import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Recall app icon: a fanned stack of photos with a sparkle, on a dusk gradient.
let S: CGFloat = 1024
let cs = CGColorSpace(name: CGColorSpace.displayP3)!
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// Flip to a top-left origin so the coordinates read like a design file.
ctx.translateBy(x: 0, y: S); ctx.scaleBy(x: 1, y: -1)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [CGFloat((hex >> 16) & 0xff) / 255,
                                         CGFloat((hex >> 8) & 0xff) / 255,
                                         CGFloat(hex & 0xff) / 255, a])!
}
func gradient(_ colors: [CGColor], _ locs: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locs)!
}

// Background: deep indigo at the top fading to warm coral at the bottom (dusk, memory).
ctx.drawLinearGradient(gradient([rgb(0x2A1F6E), rgb(0x6B3FA0), rgb(0xFF7E6B), rgb(0xFFB36B)], [0, 0.42, 0.82, 1]),
                       start: CGPoint(x: 200, y: 0), end: CGPoint(x: 824, y: S), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
// Soft glow behind the stack.
ctx.drawRadialGradient(gradient([rgb(0xFFFFFF, 0.28), rgb(0xFFFFFF, 0)], [0, 1]),
                       startCenter: CGPoint(x: 512, y: 540), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 540), endRadius: 430, options: [])

let cardW: CGFloat = 470, cardH: CGFloat = 560, radius: CGFloat = 56
let center = CGPoint(x: 512, y: 560)

func card(angle: CGFloat, dx: CGFloat, dy: CGFloat, fill: CGColor, shadow: CGFloat, body: (() -> Void)? = nil) {
    ctx.saveGState()
    ctx.translateBy(x: center.x + dx, y: center.y + dy)
    ctx.rotate(by: angle * .pi / 180)
    let rect = CGRect(x: -cardW / 2, y: -cardH / 2, width: cardW, height: cardH)
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.setShadow(offset: CGSize(width: 0, height: 22), blur: 60, color: rgb(0x1A0F40, shadow))
    ctx.addPath(path); ctx.setFillColor(fill); ctx.fillPath()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)
    if let body { ctx.addPath(path); ctx.clip(); body() }
    ctx.restoreGState()
}

// Back cards, fanned.
card(angle: -14, dx: -58, dy: 10, fill: rgb(0xFFFFFF, 0.38), shadow: 0.25)
card(angle: 9, dx: 52, dy: -4, fill: rgb(0xFFFFFF, 0.6), shadow: 0.3)

// Front card: a white print with a small sunset scene inside.
card(angle: -2, dx: 0, dy: 20, fill: rgb(0xFFFFFF), shadow: 0.45) {
    let inset: CGFloat = 34
    let photo = CGRect(x: -cardW / 2 + inset, y: -cardH / 2 + inset, width: cardW - inset * 2, height: cardH - inset * 2 - 90)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: photo, cornerWidth: 30, cornerHeight: 30, transform: nil)); ctx.clip()
    ctx.drawLinearGradient(gradient([rgb(0x4B33A8), rgb(0xC9508E), rgb(0xFF9A6B)], [0, 0.6, 1]),
                           start: CGPoint(x: 0, y: photo.minY), end: CGPoint(x: 0, y: photo.maxY), options: [])
    // Sun.
    ctx.setFillColor(rgb(0xFFE3A3)); ctx.fillEllipse(in: CGRect(x: 30, y: photo.midY - 40, width: 120, height: 120))
    // Hills.
    ctx.setFillColor(rgb(0x2A1F6E, 0.85))
    ctx.move(to: CGPoint(x: photo.minX, y: photo.maxY))
    ctx.addLine(to: CGPoint(x: photo.minX, y: photo.maxY - 110))
    ctx.addQuadCurve(to: CGPoint(x: 40, y: photo.maxY - 60), control: CGPoint(x: -90, y: photo.maxY - 220))
    ctx.addQuadCurve(to: CGPoint(x: photo.maxX, y: photo.maxY - 150), control: CGPoint(x: 140, y: photo.maxY - 230))
    ctx.addLine(to: CGPoint(x: photo.maxX, y: photo.maxY)); ctx.closePath(); ctx.fillPath()
    ctx.restoreGState()
    // Caption line on the white border, like a handwritten note on a print.
    ctx.setFillColor(rgb(0xD9D2EE))
    ctx.addPath(CGPath(roundedRect: CGRect(x: photo.minX + 10, y: photo.maxY + 36, width: 210, height: 20),
                       cornerWidth: 10, cornerHeight: 10, transform: nil)); ctx.fillPath()
}

// Sparkle: the "this one mattered" signal, top right.
func sparkle(at c: CGPoint, r: CGFloat, color: CGColor) {
    let p = CGMutablePath()
    let k = r * 0.22
    p.move(to: CGPoint(x: c.x, y: c.y - r))
    p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + k, y: c.y - k))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + k, y: c.y + k))
    p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - k, y: c.y + k))
    p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - k, y: c.y - k))
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 40, color: rgb(0xFFE9B0, 0.9))
    ctx.addPath(p); ctx.setFillColor(color); ctx.fillPath()
    ctx.restoreGState()
}
sparkle(at: CGPoint(x: 770, y: 250), r: 118, color: rgb(0xFFF6DC))
sparkle(at: CGPoint(x: 880, y: 395), r: 46, color: rgb(0xFFF6DC))

let out = URL(fileURLWithPath: CommandLine.arguments[1])
let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
CGImageDestinationFinalize(dest)
print("wrote", out.path)
