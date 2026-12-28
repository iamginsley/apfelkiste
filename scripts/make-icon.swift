#!/usr/bin/env swift
// Draws the app icon (a crate with three apps in it, the middle one an apple) and writes the AppIcon.appiconset.
// Flat shapes in the app's own colors, few enough to stay readable at 16 pt.
//   swift scripts/make-icon.swift
import AppKit

let canvas: CGFloat = 1024
let out = URL(filePath: "Apfelkiste/Resources/Assets.xcassets/AppIcon.appiconset")

func color(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

func box(_ rect: CGRect, radius: CGFloat, _ hex: UInt32) {
    color(hex).setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}

let image = NSImage(size: NSSize(width: canvas, height: canvas), flipped: false) { _ in
    // Tile on Apple's 824 pt grid.
    box(CGRect(x: 100, y: 100, width: 824, height: 824), radius: 185, 0x2F6B34)

    // Bigger and centered in the tile.
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.translateBy(x: 512, y: 512)
    ctx.scaleBy(x: 1.1, y: 1.1)
    ctx.translateBy(x: -512, y: -483)

    // Three apps standing in the crate; its front covers only their lower edge.
    box(CGRect(x: 284, y: 470, width: 142, height: 142), radius: 36, 0xF2B51D)
    box(CGRect(x: 598, y: 470, width: 142, height: 142), radius: 36, 0xFBFCF7)
    box(CGRect(x: 441, y: 482, width: 142, height: 150), radius: 36, 0x9BD655)
    // Stem and leaf turn the middle one into an apple.
    let stem = NSBezierPath()
    stem.move(to: CGPoint(x: 512, y: 624))
    stem.curve(to: CGPoint(x: 494, y: 716), controlPoint1: CGPoint(x: 512, y: 658), controlPoint2: CGPoint(x: 508, y: 692))
    stem.lineWidth = 24
    stem.lineCapStyle = .round
    color(0xD79C5F).setStroke()
    stem.stroke()
    let leaf = NSBezierPath()
    leaf.move(to: CGPoint(x: 522, y: 660))
    leaf.curve(to: CGPoint(x: 642, y: 742), controlPoint1: CGPoint(x: 526, y: 722), controlPoint2: CGPoint(x: 576, y: 752))
    leaf.curve(to: CGPoint(x: 522, y: 660), controlPoint1: CGPoint(x: 640, y: 678), controlPoint2: CGPoint(x: 588, y: 646))
    color(0x9BD655).setFill()
    leaf.fill()

    // The crate: two boards and two posts.
    box(CGRect(x: 214, y: 384, width: 596, height: 116), radius: 22, 0xD79C5F)
    box(CGRect(x: 214, y: 244, width: 596, height: 116), radius: 22, 0xD79C5F)
    box(CGRect(x: 214, y: 224, width: 64, height: 296), radius: 22, 0xB87C42)
    box(CGRect(x: 746, y: 224, width: 64, height: 296), radius: 22, 0xB87C42)
    return true
}
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let sizes: [(Int, Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
var entries: [String] = []
for (points, scale) in sizes {
    let pixels = points * scale
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
    NSGraphicsContext.restoreGraphicsState()
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try! rep.representation(using: .png, properties: [:])!.write(to: out.appending(path: name))
    entries.append("""
        { "idiom" : "mac", "scale" : "\(scale)x", "size" : "\(points)x\(points)", "filename" : "\(name)" }
    """)
}
let json = "{\n  \"images\" : [\n\(entries.joined(separator: ",\n"))\n  ],\n  \"info\" : { \"author\" : \"xcode\", \"version\" : 1 }\n}\n"
try! json.write(to: out.appending(path: "Contents.json"), atomically: true, encoding: .utf8)
print("✓ \(out.path)")
