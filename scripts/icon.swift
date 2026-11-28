// Draws the app icon: swiftc -O scripts/icon.swift -o /tmp/icon && /tmp/icon Littlefoot/Assets.xcassets/AppIcon.appiconset/icon.png
import AppKit
let n = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// CG origin is bottom-left; flip so y grows downward.
ctx.translateBy(x: 0, y: CGFloat(n)); ctx.scaleBy(x: 1, y: -1)
ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.06, blue: 0.07, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: n, height: n))
let mm: CGFloat = 32  // one "millimetre"
func line(_ r: CGRect, _ a: CGFloat) { ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: a)); ctx.fill(r) }
var i = 0
while CGFloat(i) * mm <= CGFloat(n) {
  let p = CGFloat(i) * mm
  if i % 5 == 0 { let a: CGFloat = i % 10 == 0 ? 0.16 : 0.08; line(CGRect(x: 0, y: p - 2, width: CGFloat(n), height: 4), a); line(CGRect(x: p - 2, y: 0, width: 4, height: CGFloat(n)), a) }
  let len: CGFloat = i % 10 == 0 ? 150 : i % 5 == 0 ? 100 : 60
  line(CGRect(x: 0, y: p - 3, width: len, height: 6), 0.55)
  i += 1
}
let guideY: CGFloat = 640
ctx.setFillColor(CGColor(srgbRed: 1, green: 0.82, blue: 0.1, alpha: 0.08)); ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(n), height: guideY))
ctx.setFillColor(CGColor(srgbRed: 1, green: 0.82, blue: 0.1, alpha: 0.25)); ctx.fill(CGRect(x: 0, y: guideY - 14, width: CGFloat(n), height: 28))
ctx.setFillColor(CGColor(srgbRed: 1, green: 0.82, blue: 0.1, alpha: 1)); ctx.fill(CGRect(x: 0, y: guideY - 6, width: CGFloat(n), height: 12))
let pill = CGRect(x: 512 - 190, y: guideY + 60, width: 380, height: 130)
ctx.addPath(CGPath(roundedRect: pill, cornerWidth: 65, cornerHeight: 65, transform: nil)); ctx.fillPath()
// A foot in the pill, toes up towards the guide, as it's measured.
func drawFoot(in r: CGRect) {
  func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
  let sole = CGMutablePath()
  sole.move(to: p(0.52, 1.0))
  sole.addCurve(to: p(0.2, 0.86), control1: p(0.36, 1.0), control2: p(0.2, 0.96))
  sole.addCurve(to: p(0.3, 0.58), control1: p(0.2, 0.76), control2: p(0.3, 0.68))
  sole.addCurve(to: p(0.06, 0.3), control1: p(0.3, 0.46), control2: p(0.06, 0.42))
  sole.addCurve(to: p(0.4, 0.17), control1: p(0.06, 0.2), control2: p(0.22, 0.16))
  sole.addCurve(to: p(0.94, 0.3), control1: p(0.64, 0.18), control2: p(0.92, 0.2))
  sole.addCurve(to: p(0.8, 0.74), control1: p(0.97, 0.44), control2: p(0.84, 0.6))
  sole.addCurve(to: p(0.52, 1.0), control1: p(0.78, 0.92), control2: p(0.66, 1.0))
  sole.closeSubpath()
  for t: (CGFloat, CGFloat, CGFloat, CGFloat) in [(0.22, 0.075, 0.24, 0.15), (0.45, 0.07, 0.15, 0.12), (0.61, 0.095, 0.13, 0.1), (0.75, 0.13, 0.11, 0.085), (0.87, 0.185, 0.1, 0.075)] {
    sole.addEllipse(in: CGRect(x: r.minX + (t.0 - t.2 / 2) * r.width, y: r.minY + (t.1 - t.3 / 2) * r.height, width: t.2 * r.width, height: t.3 * r.height))
  }
  ctx.setFillColor(CGColor(srgbRed: 0.06, green: 0.06, blue: 0.07, alpha: 1))
  ctx.addPath(sole); ctx.fillPath()
}
let fh: CGFloat = 104
let fw: CGFloat = fh * 0.62
drawFoot(in: CGRect(x: pill.midX - fw / 2, y: pill.midY - fh / 2 - fh * 0.02, width: fw, height: fh))
let img = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
