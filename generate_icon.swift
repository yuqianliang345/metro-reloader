import AppKit
import CoreGraphics
import Foundation

func renderIconPNGData(pixelSize: Int) throws -> Data {
    let size = CGFloat(pixelSize)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }
    rep.size = NSSize(width: size, height: size)

    NSGraphicsContext.saveGraphicsState()
    guard let context = NSGraphicsContext(bitmapImageRep: rep) else {
        throw NSError(domain: "IconGen", code: 2)
    }
    NSGraphicsContext.current = context
    let cgContext = context.cgContext
    cgContext.setAllowsAntialiasing(true)
    cgContext.setShouldAntialias(true)

    let inset = size * 0.098
    let cardRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = cardRect.width * 0.225
    let cardPath = CGPath(
        roundedRect: cardRect,
        cornerWidth: cornerRadius,
        cornerHeight: cornerRadius,
        transform: nil
    )

    cgContext.saveGState()
    cgContext.setShadow(
        offset: CGSize(width: 0, height: -size * 0.022),
        blur: size * 0.045,
        color: NSColor.black.withAlphaComponent(0.38).cgColor
    )
    cgContext.addPath(cardPath)
    cgContext.setFillColor(NSColor(calibratedRed: 0.05, green: 0.07, blue: 0.06, alpha: 1.0).cgColor)
    cgContext.fillPath()
    cgContext.restoreGState()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    cgContext.saveGState()
    cgContext.addPath(cardPath)
    cgContext.clip()

    let editorRect = cardRect
    cgContext.setFillColor(NSColor(calibratedRed: 0.055, green: 0.075, blue: 0.065, alpha: 1.0).cgColor)
    cgContext.fill(editorRect)

    let titleBarHeight = editorRect.height * 0.15
    let titleBarRect = CGRect(
        x: editorRect.minX,
        y: editorRect.maxY - titleBarHeight,
        width: editorRect.width,
        height: titleBarHeight
    )
    cgContext.setFillColor(NSColor(calibratedRed: 0.11, green: 0.135, blue: 0.125, alpha: 1.0).cgColor)
    cgContext.fill(titleBarRect)

    let gutterWidth = editorRect.width * 0.115
    let gutterRect = CGRect(
        x: editorRect.minX,
        y: editorRect.minY,
        width: gutterWidth,
        height: editorRect.height - titleBarHeight
    )
    cgContext.setFillColor(NSColor(calibratedRed: 0.08, green: 0.105, blue: 0.095, alpha: 1.0).cgColor)
    cgContext.fill(gutterRect)

    let borderColor = NSColor(calibratedRed: 0.17, green: 0.22, blue: 0.19, alpha: 1.0).cgColor
    let hairLine = max(1.0, size * 0.005)

    cgContext.setStrokeColor(borderColor)
    cgContext.setLineWidth(hairLine)
    cgContext.move(to: CGPoint(x: editorRect.minX, y: titleBarRect.minY))
    cgContext.addLine(to: CGPoint(x: editorRect.maxX, y: titleBarRect.minY))
    cgContext.strokePath()

    cgContext.move(to: CGPoint(x: gutterRect.maxX, y: editorRect.minY))
    cgContext.addLine(to: CGPoint(x: gutterRect.maxX, y: titleBarRect.minY))
    cgContext.strokePath()

    let stripeCount = 4
    let stripeSpacing = titleBarHeight * 0.145
    let stripeSpanHeight = CGFloat(stripeCount - 1) * stripeSpacing
    let firstStripeY = titleBarRect.midY - stripeSpanHeight / 2
    let closeBoxSize = titleBarHeight * 0.44
    let closeBoxRect = CGRect(
        x: titleBarRect.minX + titleBarHeight * 0.82,
        y: titleBarRect.midY - closeBoxSize / 2,
        width: closeBoxSize,
        height: closeBoxSize
    )
    let stripeLeftX = closeBoxRect.maxX + titleBarHeight * 0.28
    let stripeRightX = titleBarRect.maxX - titleBarHeight * 0.80

    cgContext.setStrokeColor(NSColor(calibratedRed: 0.23, green: 0.28, blue: 0.25, alpha: 1.0).cgColor)
    cgContext.setLineWidth(max(1.0, size * 0.004))
    for stripeIndex in 0..<stripeCount {
        let yPos = firstStripeY + CGFloat(stripeIndex) * stripeSpacing
        cgContext.move(to: CGPoint(x: stripeLeftX, y: yPos))
        cgContext.addLine(to: CGPoint(x: stripeRightX, y: yPos))
    }
    cgContext.strokePath()

    cgContext.setFillColor(NSColor(calibratedRed: 0.08, green: 0.10, blue: 0.09, alpha: 1.0).cgColor)
    cgContext.fill(closeBoxRect)
    cgContext.setStrokeColor(NSColor(calibratedRed: 0.34, green: 0.43, blue: 0.38, alpha: 1.0).cgColor)
    cgContext.setLineWidth(max(1.0, size * 0.0045))
    cgContext.stroke(closeBoxRect)

    cgContext.restoreGState()

    let rimColors = [
        NSColor.white.withAlphaComponent(0.28).cgColor,
        NSColor(calibratedRed: 0.16, green: 0.28, blue: 0.21, alpha: 0.45).cgColor
    ] as CFArray
    cgContext.saveGState()
    cgContext.addPath(cardPath)
    cgContext.setLineWidth(max(1.0, size * 0.012))
    cgContext.replacePathWithStrokedPath()
    cgContext.clip()
    if let rimGradient = CGGradient(colorsSpace: colorSpace, colors: rimColors, locations: [0.0, 1.0]) {
        cgContext.drawLinearGradient(
            rimGradient,
            start: CGPoint(x: cardRect.midX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.midX, y: cardRect.minY),
            options: []
        )
    }
    cgContext.restoreGState()

    let codeFont = NSFont(name: "Menlo-Bold", size: size * 0.148)
        ?? NSFont.monospacedSystemFont(ofSize: size * 0.148, weight: .bold)
    let lineNumFont = NSFont(name: "Menlo-Bold", size: size * 0.068)
        ?? NSFont.monospacedSystemFont(ofSize: size * 0.068, weight: .semibold)

    let inkColor = NSColor(calibratedRed: 0.24, green: 0.91, blue: 0.49, alpha: 1.0)
    let mutedInkColor = NSColor(calibratedRed: 0.28, green: 0.52, blue: 0.37, alpha: 1.0)

    let codeAreaCenterY = (editorRect.minY + titleBarRect.minY) / 2 + size * 0.048
    let lineGap = size * 0.205
    let row1Y = codeAreaCenterY + lineGap * 0.50
    let row2Y = codeAreaCenterY - lineGap * 0.50
    let codeStartX = gutterRect.maxX + editorRect.width * 0.042

    let line1 = NSAttributedString(
        string: "metro_",
        attributes: [.font: codeFont, .foregroundColor: inkColor]
    )
    let line2 = NSAttributedString(
        string: "reload_",
        attributes: [.font: codeFont, .foregroundColor: inkColor]
    )

    let line1Size = line1.size()
    let line2Size = line2.size()
    cgContext.saveGState()
    cgContext.setShadow(
        offset: .zero,
        blur: size * 0.022,
        color: NSColor(calibratedRed: 0.18, green: 0.90, blue: 0.45, alpha: 0.26).cgColor
    )
    line1.draw(at: CGPoint(x: codeStartX, y: row1Y - line1Size.height / 2))
    line2.draw(at: CGPoint(x: codeStartX, y: row2Y - line2Size.height / 2))
    cgContext.restoreGState()

    let num1 = NSAttributedString(
        string: "1",
        attributes: [.font: lineNumFont, .foregroundColor: mutedInkColor]
    )
    let num2 = NSAttributedString(
        string: "2",
        attributes: [.font: lineNumFont, .foregroundColor: mutedInkColor]
    )
    let num1Size = num1.size()
    let num2Size = num2.size()
    num1.draw(at: CGPoint(x: gutterRect.midX - num1Size.width / 2, y: row1Y - num1Size.height / 2))
    num2.draw(at: CGPoint(x: gutterRect.midX - num2Size.width / 2, y: row2Y - num2Size.height / 2))

    NSGraphicsContext.restoreGraphicsState()

    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 3)
    }
    return pngData
}

func appendBigEndianUInt32(_ value: UInt32, to data: inout Data) {
    var bigEndian = value.bigEndian
    withUnsafeBytes(of: &bigEndian) { bytes in
        data.append(contentsOf: bytes)
    }
}

func buildICNSData() throws -> (icns: Data, preview1024: Data) {
    let chunkSpecs: [(String, Int)] = [
        ("icp4", 16),
        ("ic11", 32),
        ("icp5", 32),
        ("ic12", 64),
        ("ic07", 128),
        ("ic13", 256),
        ("ic08", 256),
        ("ic14", 512),
        ("ic09", 512),
        ("ic10", 1024)
    ]

    var cachedPNG: [Int: Data] = [:]
    var chunksData = Data()

    for (tag, pixelSize) in chunkSpecs {
        let png: Data
        if let existing = cachedPNG[pixelSize] {
            png = existing
        } else {
            let generated = try renderIconPNGData(pixelSize: pixelSize)
            cachedPNG[pixelSize] = generated
            png = generated
        }
        chunksData.append(contentsOf: tag.utf8)
        appendBigEndianUInt32(UInt32(8 + png.count), to: &chunksData)
        chunksData.append(png)
    }

    var icnsData = Data()
    icnsData.append(contentsOf: "icns".utf8)
    appendBigEndianUInt32(UInt32(8 + chunksData.count), to: &icnsData)
    icnsData.append(chunksData)

    guard let preview = cachedPNG[1024] else {
        throw NSError(domain: "IconGen", code: 4)
    }
    return (icnsData, preview)
}

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output-icns> [preview-png]\n", stderr)
    exit(1)
}

let outputICNS = URL(fileURLWithPath: CommandLine.arguments[1])
let result = try buildICNSData()
try result.icns.write(to: outputICNS)
if CommandLine.arguments.count >= 3 {
    let previewURL = URL(fileURLWithPath: CommandLine.arguments[2])
    try result.preview1024.write(to: previewURL)
}
