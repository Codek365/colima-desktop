import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output.iconset>\n", stderr)
    exit(1)
}

let iconsetPath = CommandLine.arguments[1]
let fm = FileManager.default
try? fm.removeItem(atPath: iconsetPath)
try fm.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func renderIcon(size: Int) -> Data? {
    let px = size
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(px)
    let inset = s * 0.06
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = s * 0.22

    // Rounded macOS squircle background
    let bgPath = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.08, green: 0.11, blue: 0.19, alpha: 1.0),
        NSColor(calibratedRed: 0.10, green: 0.19, blue: 0.34, alpha: 1.0),
        NSColor(calibratedRed: 0.07, green: 0.36, blue: 0.45, alpha: 1.0)
    ])
    gradient?.draw(in: bgPath, angle: 55)

    // Subtle rim highlight
    NSColor(white: 1.0, alpha: 0.16).setStroke()
    bgPath.lineWidth = max(1.0, s * 0.014)
    bgPath.stroke()

    // Glowing orb accent
    let orbRect = CGRect(x: s * 0.20, y: s * 0.22, width: s * 0.60, height: s * 0.60)
    let orbGradient = NSGradient(starting: NSColor(calibratedRed: 0.18, green: 0.84, blue: 0.68, alpha: 0.26),
                                 ending: NSColor(calibratedRed: 0.20, green: 0.56, blue: 0.98, alpha: 0.0))
    orbGradient?.draw(in: NSBezierPath(ovalIn: orbRect), relativeCenterPosition: .zero)

    // Three stacked container slices (OrbStack-meets-Colima emblem)
    let layers: [(CGFloat, NSColor)] = [
        (0.28, NSColor(calibratedRed: 0.24, green: 0.58, blue: 0.98, alpha: 0.92)),
        (0.45, NSColor(calibratedRed: 0.20, green: 0.78, blue: 0.88, alpha: 0.95)),
        (0.62, NSColor(calibratedRed: 0.28, green: 0.90, blue: 0.66, alpha: 0.98))
    ]

    for (yNorm, color) in layers {
        let w = s * 0.54
        let h = s * 0.125
        let x = (s - w) / 2.0
        let y = s * yNorm
        let sliceRect = CGRect(x: x, y: y, width: w, height: h)
        let slicePath = NSBezierPath(roundedRect: sliceRect, xRadius: h * 0.38, yRadius: h * 0.38)
        color.setFill()
        slicePath.fill()

        NSColor(white: 1.0, alpha: 0.25).setStroke()
        slicePath.lineWidth = max(0.75, s * 0.008)
        slicePath.stroke()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for (filename, px) in specs {
    if let data = renderIcon(size: px) {
        let outURL = URL(fileURLWithPath: iconsetPath).appendingPathComponent(filename)
        try data.write(to: outURL)
    }
}
