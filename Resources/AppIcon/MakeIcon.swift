import AppKit

// Renders a 1024x1024 macOS app icon: hourglass glyph on a blue gradient squircle.
let output = CommandLine.arguments[1]
let canvas: CGFloat = 1024
let image = NSImage(size: NSSize(width: canvas, height: canvas))
image.lockFocus()
guard let ctx = NSGraphicsContext.current?.cgContext else { exit(1) }

// macOS icon grid: the tile is ~824pt on a 1024pt canvas.
let tile: CGFloat = 824
let inset = (canvas - tile) / 2
let tileRect = CGRect(x: inset, y: inset, width: tile, height: tile)
let radius = tile * 0.2237
let path = NSBezierPath(roundedRect: tileRect, xRadius: radius, yRadius: radius)

// Soft drop shadow.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 40, color: NSColor.black.withAlphaComponent(0.28).cgColor)
NSColor(calibratedRed: 0.20, green: 0.45, blue: 0.95, alpha: 1).setFill()
path.fill()
ctx.restoreGState()

// Gradient fill.
ctx.saveGState()
path.addClip()
let gradient = NSGradient(colorsAndLocations:
    (NSColor(calibratedRed: 0.47, green: 0.71, blue: 1.00, alpha: 1), 0.0),
    (NSColor(calibratedRed: 0.30, green: 0.54, blue: 0.98, alpha: 1), 0.45),
    (NSColor(calibratedRed: 0.14, green: 0.33, blue: 0.90, alpha: 1), 1.0)
)!
gradient.draw(in: tileRect, angle: -90)
ctx.restoreGState()

// Hourglass glyph.
// Hierarchical white: filled sand is solid, the glass outline is translucent.
let config = NSImage.SymbolConfiguration(pointSize: 520, weight: .medium)
    .applying(NSImage.SymbolConfiguration(hierarchicalColor: .white))
if let symbol = NSImage(systemSymbolName: "hourglass.bottomhalf.filled", accessibilityDescription: nil)?
    .withSymbolConfiguration(config) {
    let size = symbol.size
    let scale = min(tile * 0.62 / size.height, tile * 0.62 / size.width)
    let drawSize = NSSize(width: size.width * scale, height: size.height * scale)
    let origin = NSPoint(x: tileRect.midX - drawSize.width / 2, y: tileRect.midY - drawSize.height / 2)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: NSColor.black.withAlphaComponent(0.25).cgColor)
    symbol.draw(in: NSRect(origin: origin, size: drawSize))
    ctx.restoreGState()
}

image.unlockFocus()
guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
try! png.write(to: URL(fileURLWithPath: output))
print("wrote \(output)")
