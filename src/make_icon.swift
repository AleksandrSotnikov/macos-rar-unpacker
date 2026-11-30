// Рисует значок приложения 1024×1024: фиолетовая плашка, коробка-архив и надпись RAR.
// Использование: make_icon out.png
import AppKit

let px = 1024
let s = CGFloat(px)
guard CommandLine.arguments.count == 2,
      let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                 isPlanar: false, colorSpaceName: .deviceRGB,
                                 bytesPerRow: 0, bitsPerPixel: 0)
else { fputs("usage: make_icon out.png\n", stderr); exit(1) }
rep.size = NSSize(width: s, height: s)

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Плашка по сетке значков macOS: 824×824 с отступом 100 и мягкой тенью.
let body = NSRect(x: 100, y: 100, width: 824, height: 824)
let plate = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
shadow.shadowBlurRadius = 28
shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.set()
NSColor.black.setFill()
plate.fill()
NSGraphicsContext.restoreGraphicsState()
NSGradient(starting: NSColor(srgbRed: 0.58, green: 0.40, blue: 1.00, alpha: 1),
           ending: NSColor(srgbRed: 0.29, green: 0.15, blue: 0.74, alpha: 1))!
    .draw(in: plate, angle: -90)

// Коробка-архив (SF Symbols).
let config = NSImage.SymbolConfiguration(pointSize: 330, weight: .semibold)
    .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
if let sym = NSImage(systemSymbolName: "archivebox.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(config) {
    let sz = sym.size
    sym.draw(in: NSRect(x: (s - sz.width) / 2, y: 610 - sz.height / 2, width: sz.width, height: sz.height))
}

// Надпись RAR.
let base = NSFont.systemFont(ofSize: 200, weight: .heavy)
let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 200) } ?? base
let text = NSAttributedString(string: "RAR", attributes: [
    .font: font,
    .foregroundColor: NSColor.white,
    .kern: 10,
])
let ts = text.size()
text.draw(at: NSPoint(x: (s - ts.width) / 2 + 5, y: 165))

NSGraphicsContext.restoreGraphicsState()
guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
