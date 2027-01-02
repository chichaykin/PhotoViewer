#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

enum IconBuildError: Error, CustomStringConvertible {
    case imageLoadFailed(String)
    case contextCreationFailed
    case pngWriteFailed(String)
    case iconutilFailed(Int32, String)
    case actoolFailed(Int32, String)

    var description: String {
        switch self {
        case .imageLoadFailed(let path):
            return "Failed to load source artwork at: \(path)"
        case .contextCreationFailed:
            return "Failed to create CoreGraphics bitmap context"
        case .pngWriteFailed(let path):
            return "Failed to write PNG to: \(path)"
        case .iconutilFailed(let code, let output):
            return "iconutil failed with exit code \(code): \(output)"
        case .actoolFailed(let code, let output):
            return "actool failed with exit code \(code): \(output)"
        }
    }
}

func makeRGBAContext(size: Int, colorSpace: CGColorSpace) throws -> CGContext {
    guard let context = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw IconBuildError.contextCreationFailed
    }
    return context
}

func loadCGImage(from url: URL) throws -> CGImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw IconBuildError.imageLoadFailed(url.path)
    }
    return image
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(
        url as CFURL,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else {
        throw IconBuildError.pngWriteFailed(url.path)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw IconBuildError.pngWriteFailed(url.path)
    }
}

func aspectFillRect(sourceSize: CGSize, into targetRect: CGRect) -> CGRect {
    let sourceAspect = sourceSize.width / max(sourceSize.height, 1)
    let targetAspect = targetRect.width / max(targetRect.height, 1)
    if sourceAspect > targetAspect {
        let height = targetRect.height
        let width = height * sourceAspect
        let x = targetRect.midX - width / 2
        return CGRect(x: x, y: targetRect.minY, width: width, height: height)
    } else {
        let width = targetRect.width
        let height = width / max(sourceAspect, 0.0001)
        let y = targetRect.midY - height / 2
        return CGRect(x: targetRect.minX, y: y, width: width, height: height)
    }
}

func renderMasterIcon(from artwork: CGImage, size: Int = 1024) throws -> CGImage {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let context = try makeRGBAContext(size: size, colorSpace: colorSpace)

    // Fully transparent background
    context.clear(CGRect(x: 0, y: 0, width: size, height: size))

    // macOS HIG standard icon tile: 824x824 centered inside 1024x1024
    let tileRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let cornerRadius: CGFloat = 185.4
    let squirclePath = SwiftUI.Path(roundedRect: tileRect, cornerRadius: cornerRadius, style: .continuous).cgPath

    // Subtle macOS ambient / contact drop shadow
    context.saveGState()
    let shadowColor = CGColor(colorSpace: colorSpace, components: [0.0, 0.0, 0.0, 0.36])!
    context.setShadow(offset: CGSize(width: 0, height: -14), blur: 24, color: shadowColor)
    context.setFillColor(CGColor(colorSpace: colorSpace, components: [0.05, 0.06, 0.08, 1.0])!)
    context.addPath(squirclePath)
    context.fillPath()
    context.restoreGState()

    // Clip to continuous squircle and draw artwork
    context.saveGState()
    context.addPath(squirclePath)
    context.clip()
    context.interpolationQuality = .high

    let sourceSize = CGSize(width: artwork.width, height: artwork.height)
    let drawRect = aspectFillRect(sourceSize: sourceSize, into: tileRect)
    context.draw(artwork, in: drawRect)

    // Top-weighted subtle inner specular rim highlight so the dark edge separates cleanly on light & dark Docks
    let rimRect = tileRect.insetBy(dx: 0.75, dy: 0.75)
    let rimCornerRadius = max(cornerRadius - 0.75, 0)
    let rimPath = SwiftUI.Path(roundedRect: rimRect, cornerRadius: rimCornerRadius, style: .continuous).cgPath

    context.saveGState()
    context.addPath(rimPath)
    context.setLineWidth(2.5)
    context.replacePathWithStrokedPath()
    context.clip()

    let rimColors = [
        CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.22])!,
        CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.10])!,
        CGColor(colorSpace: colorSpace, components: [1.0, 1.0, 1.0, 0.06])!
    ] as CFArray
    let rimLocations: [CGFloat] = [0.0, 0.45, 1.0]
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: rimColors, locations: rimLocations) {
        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: tileRect.midX, y: tileRect.maxY),
            end: CGPoint(x: tileRect.midX, y: tileRect.minY),
            options: []
        )
    }
    context.restoreGState()

    context.restoreGState()

    guard let result = context.makeImage() else {
        throw IconBuildError.contextCreationFailed
    }
    return result
}

func renderResized(_ master: CGImage, size: Int) throws -> CGImage {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    let context = try makeRGBAContext(size: size, colorSpace: colorSpace)
    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    context.clear(rect)
    context.interpolationQuality = .high
    context.draw(master, in: rect)
    guard let result = context.makeImage() else {
        throw IconBuildError.contextCreationFailed
    }
    return result
}

func runIconutil(iconsetURL: URL, outputURL: URL) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    process.arguments = ["-c", "icns", iconsetURL.path, "-o", outputURL.path]

    let outputPipe = Pipe()
    process.standardError = outputPipe
    process.standardOutput = outputPipe

    try process.run()
    let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()

    if process.terminationStatus != 0 {
        let combined = String(data: outputData, encoding: .utf8) ?? ""
        throw IconBuildError.iconutilFailed(process.terminationStatus, combined.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

func runActool(xcassetsURL: URL, compileDirURL: URL, partialPlistURL: URL) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
    process.arguments = [
        "actool",
        xcassetsURL.path,
        "--compile", compileDirURL.path,
        "--platform", "macosx",
        "--minimum-deployment-target", "15.0",
        "--app-icon", "AppIcon",
        "--output-partial-info-plist", partialPlistURL.path
    ]

    let outputPipe = Pipe()
    process.standardError = outputPipe
    process.standardOutput = outputPipe

    try process.run()
    let outputData = outputPipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()

    if process.terminationStatus != 0 {
        let combined = String(data: outputData, encoding: .utf8) ?? ""
        throw IconBuildError.actoolFailed(process.terminationStatus, combined.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

func main() throws {
    let args = Array(CommandLine.arguments.dropFirst())
    let inputPath = args.count > 0 ? args[0] : "Resources/AppIcon/AppIcon-artwork.png"
    let outputPNGPath = args.count > 1 ? args[1] : "Resources/AppIcon/AppIcon.png"
    let outputICNSPath = args.count > 2 ? args[2] : "Resources/AppIcon/AppIcon.icns"
    let outputAssetsCarPath = args.count > 3 ? args[3] : "Resources/AppIcon/Assets.car"

    let inputURL = URL(fileURLWithPath: inputPath)
    let outputPNGURL = URL(fileURLWithPath: outputPNGPath)
    let outputICNSURL = URL(fileURLWithPath: outputICNSPath)
    let outputAssetsCarURL = URL(fileURLWithPath: outputAssetsCarPath)

    let fm = FileManager.default
    try fm.createDirectory(at: outputPNGURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try fm.createDirectory(at: outputICNSURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try fm.createDirectory(at: outputAssetsCarURL.deletingLastPathComponent(), withIntermediateDirectories: true)

    let artwork = try loadCGImage(from: inputURL)
    let master = try renderMasterIcon(from: artwork, size: 1024)
    try writePNG(master, to: outputPNGURL)

    let tempRoot = fm.temporaryDirectory.appendingPathComponent("PhotoViewerIcon-\(UUID().uuidString)", isDirectory: true)
    let iconsetURL = tempRoot.appendingPathComponent("AppIcon.iconset", isDirectory: true)
    let xcassetsURL = tempRoot.appendingPathComponent("Assets.xcassets", isDirectory: true)
    let appiconsetURL = xcassetsURL.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
    let compileDirURL = tempRoot.appendingPathComponent("compiled", isDirectory: true)
    let partialPlistURL = tempRoot.appendingPathComponent("partial.plist")

    try fm.createDirectory(at: iconsetURL, withIntermediateDirectories: true)
    try fm.createDirectory(at: appiconsetURL, withIntermediateDirectories: true)
    try fm.createDirectory(at: compileDirURL, withIntermediateDirectories: true)
    defer {
        try? fm.removeItem(at: tempRoot)
    }

    let entries: [(name: String, sizePt: String, scale: String, pixels: Int)] = [
        ("icon_16x16.png", "16x16", "1x", 16),
        ("icon_16x16@2x.png", "16x16", "2x", 32),
        ("icon_32x32.png", "32x32", "1x", 32),
        ("icon_32x32@2x.png", "32x32", "2x", 64),
        ("icon_128x128.png", "128x128", "1x", 128),
        ("icon_128x128@2x.png", "128x128", "2x", 256),
        ("icon_256x256.png", "256x256", "1x", 256),
        ("icon_256x256@2x.png", "256x256", "2x", 512),
        ("icon_512x512.png", "512x512", "1x", 512),
        ("icon_512x512@2x.png", "512x512", "2x", 1024)
    ]

    for entry in entries {
        let resized = (entry.pixels == 1024) ? master : try renderResized(master, size: entry.pixels)
        try writePNG(resized, to: iconsetURL.appendingPathComponent(entry.name))
        try writePNG(resized, to: appiconsetURL.appendingPathComponent(entry.name))
    }

    try runIconutil(iconsetURL: iconsetURL, outputURL: outputICNSURL)

    let rootContentsJSON = """
    {
      "info" : {
        "author" : "xcode",
        "version" : 1
      }
    }
    """
    try rootContentsJSON.write(to: xcassetsURL.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

    let imagesArray: [[String: String]] = entries.map { entry in
        [
            "filename": entry.name,
            "idiom": "mac",
            "scale": entry.scale,
            "size": entry.sizePt
        ]
    }
    let appIconContents: [String: Any] = [
        "images": imagesArray,
        "info": [
            "author": "xcode",
            "version": 1
        ]
    ]
    let appIconContentsData = try JSONSerialization.data(withJSONObject: appIconContents, options: [.prettyPrinted, .sortedKeys])
    try appIconContentsData.write(to: appiconsetURL.appendingPathComponent("Contents.json"), options: .atomic)

    try runActool(xcassetsURL: xcassetsURL, compileDirURL: compileDirURL, partialPlistURL: partialPlistURL)

    let compiledAssetsCarURL = compileDirURL.appendingPathComponent("Assets.car")
    if fm.fileExists(atPath: outputAssetsCarURL.path) {
        try fm.removeItem(at: outputAssetsCarURL)
    }
    try fm.copyItem(at: compiledAssetsCarURL, to: outputAssetsCarURL)

    if let plistData = try? Data(contentsOf: partialPlistURL),
       let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any] {
        print("actool partial Info.plist:", plist)
    }

    print("Generated \(outputPNGURL.path), \(outputICNSURL.path), and \(outputAssetsCarURL.path)")
}

do {
    try main()
} catch {
    fputs("Error: \(error)\n", stderr)
    exit(1)
}
