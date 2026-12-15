import Cocoa

func renderIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext

    // macOS standard squircle margin (~10% inset)
    let inset = s * 0.095
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225

    // Drop shadow
    cg.saveGState()
    cg.setShadow(
        offset: CGSize(width: 0, height: -s * 0.02),
        blur: s * 0.045,
        color: NSColor(calibratedWhite: 0, alpha: 0.32).cgColor
    )
    let bgPath = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSColor(calibratedRed: 0.09, green: 0.25, blue: 0.68, alpha: 1.0).setFill()
    bgPath.fill()
    cg.restoreGState()

    // Clip to squircle and draw rich blue-indigo gradient
    cg.saveGState()
    bgPath.addClip()
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let gradColors = [
        CGColor(red: 0.20, green: 0.58, blue: 0.99, alpha: 1.0),
        CGColor(red: 0.09, green: 0.28, blue: 0.78, alpha: 1.0)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: [0.0, 1.0]) {
        cg.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
    }

    // Subtle inner highlight border
    NSColor(calibratedWhite: 1.0, alpha: 0.22).setStroke()
    bgPath.lineWidth = max(1.0, s * 0.015)
    bgPath.stroke()

    // Draw stylized keyboard base card inside the icon
    let kbWidth = rect.width * 0.68
    let kbHeight = rect.height * 0.36
    let kbRect = CGRect(
        x: rect.midX - kbWidth / 2,
        y: rect.minY + rect.height * 0.17,
        width: kbWidth,
        height: kbHeight
    )
    let kbPath = NSBezierPath(roundedRect: kbRect, xRadius: s * 0.045, yRadius: s * 0.045)
    NSColor(calibratedWhite: 1.0, alpha: 0.18).setFill()
    kbPath.fill()

    // Draw mini keycaps (2 rows + spacebar)
    NSColor(calibratedWhite: 1.0, alpha: 0.90).setFill()
    let padX = kbWidth * 0.08
    let padY = kbHeight * 0.15
    let cols = 5
    let gap = kbWidth * 0.04
    let keyW = (kbWidth - padX * 2 - gap * CGFloat(cols - 1)) / CGFloat(cols)
    let keyH = kbHeight * 0.21
    let keyR = max(1.0, s * 0.012)

    for row in 0..<2 {
        let y = kbRect.maxY - padY - keyH - CGFloat(row) * (keyH + kbHeight * 0.09)
        for col in 0..<cols {
            let x = kbRect.minX + padX + CGFloat(col) * (keyW + gap)
            let kPath = NSBezierPath(roundedRect: CGRect(x: x, y: y, width: keyW, height: keyH), xRadius: keyR, yRadius: keyR)
            kPath.fill()
        }
    }
    // Spacebar
    let spaceW = kbWidth * 0.48
    let spaceRect = CGRect(
        x: kbRect.midX - spaceW / 2,
        y: kbRect.minY + padY,
        width: spaceW,
        height: keyH * 0.88
    )
    NSBezierPath(roundedRect: spaceRect, xRadius: keyR, yRadius: keyR).fill()

    // Draw crisp padlock above keyboard
    let lockBodyW = rect.width * 0.25
    let lockBodyH = rect.height * 0.19
    let lockBodyRect = CGRect(
        x: rect.midX - lockBodyW / 2,
        y: kbRect.maxY + rect.height * 0.06,
        width: lockBodyW,
        height: lockBodyH
    )

    // Shackle arc
    let shackleW = lockBodyW * 0.56
    let shackleLineW = max(1.5, s * 0.036)
    let shacklePath = NSBezierPath()
    let shackleCenterX = lockBodyRect.midX
    let shackleBaseY = lockBodyRect.maxY - s * 0.01
    let shackleTopCenterY = lockBodyRect.maxY + lockBodyH * 0.26
    shacklePath.move(to: CGPoint(x: shackleCenterX - shackleW / 2, y: shackleBaseY))
    shacklePath.line(to: CGPoint(x: shackleCenterX - shackleW / 2, y: shackleTopCenterY))
    shacklePath.appendArc(
        withCenter: CGPoint(x: shackleCenterX, y: shackleTopCenterY),
        radius: shackleW / 2,
        startAngle: 180,
        endAngle: 0,
        clockwise: true
    )
    shacklePath.line(to: CGPoint(x: shackleCenterX + shackleW / 2, y: shackleBaseY))
    shacklePath.lineWidth = shackleLineW
    shacklePath.lineCapStyle = .round
    NSColor.white.setStroke()
    shacklePath.stroke()

    // Padlock body
    let lockBodyPath = NSBezierPath(roundedRect: lockBodyRect, xRadius: s * 0.035, yRadius: s * 0.035)
    NSColor.white.setFill()
    lockBodyPath.fill()

    // Keyhole dot inside padlock
    let holeR = lockBodyW * 0.11
    let holeRect = CGRect(
        x: lockBodyRect.midX - holeR,
        y: lockBodyRect.midY - holeR,
        width: holeR * 2,
        height: holeR * 2
    )
    NSColor(calibratedRed: 0.10, green: 0.34, blue: 0.82, alpha: 1.0).setFill()
    NSBezierPath(ovalIn: holeRect).fill()

    cg.restoreGState()
    NSGraphicsContext.restoreGraphicsState()

    return rep.representation(using: .png, properties: [:])
}

let outputDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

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

for (filename, px) in specs {
    guard let png = renderIcon(size: px) else {
        fputs("Failed to render \(filename)\n", stderr)
        exit(1)
    }
    let url = URL(fileURLWithPath: outputDir).appendingPathComponent(filename)
    try png.write(to: url)
}
print("Generated iconset at \(outputDir)")
