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
        color: NSColor.black.withAlphaComponent(0.42).cgColor
    )
    cgContext.addPath(cardPath)
    cgContext.setFillColor(NSColor(calibratedRed: 0.04, green: 0.06, blue: 0.05, alpha: 1.0).cgColor)
    cgContext.fillPath()
    cgContext.restoreGState()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    cgContext.saveGState()
    cgContext.addPath(cardPath)
    cgContext.clip()

    let bgColors = [
        NSColor(calibratedRed: 0.085, green: 0.115, blue: 0.098, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.045, green: 0.065, blue: 0.055, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.028, green: 0.040, blue: 0.034, alpha: 1.0).cgColor
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0]) {
        cgContext.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.maxX, y: cardRect.minY),
            options: []
        )
    }

    let ambientColors = [
        NSColor(calibratedRed: 0.16, green: 0.78, blue: 0.44, alpha: 0.14).cgColor,
        NSColor(calibratedRed: 0.16, green: 0.78, blue: 0.44, alpha: 0.0).cgColor
    ] as CFArray
    if let ambientGradient = CGGradient(colorsSpace: colorSpace, colors: ambientColors, locations: [0.0, 1.0]) {
        cgContext.drawRadialGradient(
            ambientGradient,
            startCenter: CGPoint(x: size * 0.54, y: size * 0.46),
            startRadius: 0,
            endCenter: CGPoint(x: size * 0.54, y: size * 0.46),
            endRadius: cardRect.width * 0.62,
            options: []
        )
    }

    if pixelSize >= 64 {
        let scanlineStep = max(2.0, size * 0.014)
        cgContext.setFillColor(NSColor.black.withAlphaComponent(0.10).cgColor)
        var scanY = cardRect.minY
        while scanY < cardRect.maxY {
            cgContext.fill(CGRect(x: cardRect.minX, y: scanY, width: cardRect.width, height: scanlineStep * 0.38))
            scanY += scanlineStep
        }
    }

    let titleBarHeight = cardRect.height * 0.125
    let titleBarRect = CGRect(
        x: cardRect.minX,
        y: cardRect.maxY - titleBarHeight,
        width: cardRect.width,
        height: titleBarHeight
    )
    cgContext.setFillColor(NSColor.white.withAlphaComponent(0.035).cgColor)
    cgContext.fill(titleBarRect)

    cgContext.setStrokeColor(NSColor.white.withAlphaComponent(0.08).cgColor)
    cgContext.setLineWidth(max(1.0, size * 0.003))
    cgContext.move(to: CGPoint(x: cardRect.minX, y: titleBarRect.minY))
    cgContext.addLine(to: CGPoint(x: cardRect.maxX, y: titleBarRect.minY))
    cgContext.strokePath()

    let dotSize = size * 0.022
    let dotY = titleBarRect.midY - dotSize / 2
    let dotX = cardRect.minX + cardRect.width * 0.12
    cgContext.setFillColor(NSColor(calibratedRed: 0.25, green: 0.90, blue: 0.50, alpha: 0.78).cgColor)
    cgContext.fillEllipse(in: CGRect(x: dotX, y: dotY, width: dotSize, height: dotSize))

    let portLabelFont = NSFont(name: "Menlo-Bold", size: size * 0.042)
        ?? NSFont.monospacedSystemFont(ofSize: size * 0.042, weight: .semibold)
    let portLabel = NSAttributedString(
        string: ":8081",
        attributes: [
            .font: portLabelFont,
            .foregroundColor: NSColor(calibratedRed: 0.36, green: 0.64, blue: 0.47, alpha: 0.55)
        ]
    )
    let portSize = portLabel.size()
    portLabel.draw(at: CGPoint(
        x: cardRect.maxX - cardRect.width * 0.12 - portSize.width,
        y: titleBarRect.midY - portSize.height / 2
    ))

    let sheenPath = CGMutablePath()
    sheenPath.move(to: CGPoint(x: cardRect.minX, y: cardRect.maxY))
    sheenPath.addLine(to: CGPoint(x: cardRect.maxX * 0.72, y: cardRect.maxY))
    sheenPath.addLine(to: CGPoint(x: cardRect.minX + cardRect.width * 0.26, y: cardRect.minY))
    sheenPath.addLine(to: CGPoint(x: cardRect.minX, y: cardRect.minY))
    sheenPath.closeSubpath()
    cgContext.addPath(sheenPath)
    let sheenColors = [
        NSColor.white.withAlphaComponent(0.065).cgColor,
        NSColor.white.withAlphaComponent(0.0).cgColor
    ] as CFArray
    cgContext.saveGState()
    cgContext.clip()
    if let sheenGradient = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
        cgContext.drawLinearGradient(
            sheenGradient,
            start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.midX, y: cardRect.midY),
            options: []
        )
    }
    cgContext.restoreGState()

    cgContext.restoreGState()

    let rimColors = [
        NSColor.white.withAlphaComponent(0.32).cgColor,
        NSColor(calibratedRed: 0.18, green: 0.36, blue: 0.26, alpha: 0.35).cgColor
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

    let topFont = NSFont(name: "Menlo-Bold", size: size * 0.128)
        ?? NSFont.monospacedSystemFont(ofSize: size * 0.128, weight: .bold)
    let mainFont = NSFont(name: "Menlo-Bold", size: size * 0.146)
        ?? NSFont.monospacedSystemFont(ofSize: size * 0.146, weight: .bold)
    let lineNumFont = NSFont(name: "Menlo-Bold", size: size * 0.056)
        ?? NSFont.monospacedSystemFont(ofSize: size * 0.056, weight: .semibold)

    let softGreen = NSColor(calibratedRed: 0.22, green: 0.76, blue: 0.44, alpha: 0.95)
    let brightGreen = NSColor(calibratedRed: 0.30, green: 0.96, blue: 0.55, alpha: 1.0)
    let gutterGreen = NSColor(calibratedRed: 0.26, green: 0.46, blue: 0.34, alpha: 0.75)

    let codeAreaCenterY = (cardRect.minY + titleBarRect.minY) / 2 + size * 0.025
    let lineGap = size * 0.205
    let row1Y = codeAreaCenterY + lineGap * 0.52
    let row2Y = codeAreaCenterY - lineGap * 0.50
    let gutterCenterX = cardRect.minX + cardRect.width * 0.095
    let codeStartX = cardRect.minX + cardRect.width * 0.160

    let line1 = NSAttributedString(
        string: "metro_",
        attributes: [.font: topFont, .foregroundColor: softGreen]
    )
    let line2 = NSAttributedString(
        string: "reload",
        attributes: [.font: mainFont, .foregroundColor: brightGreen]
    )

    let line1Size = line1.size()
    let line2Size = line2.size()
    cgContext.saveGState()
    cgContext.setShadow(
        offset: .zero,
        blur: size * 0.026,
        color: NSColor(calibratedRed: 0.22, green: 0.95, blue: 0.50, alpha: 0.32).cgColor
    )
    line1.draw(at: CGPoint(x: codeStartX, y: row1Y - line1Size.height / 2))
    line2.draw(at: CGPoint(x: codeStartX, y: row2Y - line2Size.height / 2))

    let cursorWidth = size * 0.058
    let cursorHeight = line2Size.height * 0.72
    let cursorRect = CGRect(
        x: codeStartX + line2Size.width + size * 0.016,
        y: row2Y - cursorHeight / 2 + size * 0.004,
        width: cursorWidth,
        height: cursorHeight
    )
    let cursorPath = CGPath(
        roundedRect: cursorRect,
        cornerWidth: size * 0.014,
        cornerHeight: size * 0.014,
        transform: nil
    )
    cgContext.addPath(cursorPath)
    cgContext.setFillColor(brightGreen.cgColor)
    cgContext.fillPath()
    cgContext.restoreGState()

    let num1 = NSAttributedString(
        string: "1",
        attributes: [.font: lineNumFont, .foregroundColor: gutterGreen]
    )
    let num2 = NSAttributedString(
        string: "2",
        attributes: [.font: lineNumFont, .foregroundColor: gutterGreen]
    )
    let num1Size = num1.size()
    let num2Size = num2.size()
    num1.draw(at: CGPoint(x: gutterCenterX - num1Size.width / 2, y: row1Y - num1Size.height / 2))
    num2.draw(at: CGPoint(x: gutterCenterX - num2Size.width / 2, y: row2Y - num2Size.height / 2))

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
