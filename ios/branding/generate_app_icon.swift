// Run from the repository root: swift ios/branding/generate_app_icon.swift
// Regenerate the opaque iOS catalog from the shared launcher artwork.
// Only the iOS catalog is written. No Flutter build or external packages needed.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let catalog = root.appendingPathComponent("ios/Runner/Assets.xcassets/AppIcon.appiconset")
let branding = root.appendingPathComponent("ios/branding")
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let master = branding.appendingPathComponent("customer-app-icon-1024.png")
guard let imageSource = CGImageSourceCreateWithURL(master as CFURL, nil),
      let source = CGImageSourceCreateImageAtIndex(imageSource, 0, nil),
      source.width == 1024, source.height == 1024 else {
    fatalError("Expected a 1024×1024 launcher icon at \(master.path)")
}

func context(_ pixels: Int) -> CGContext {
    CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
              bytesPerRow: pixels * 4, space: colorSpace,
              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
}

func writePNG(_ url: URL, pixels: Int) {
    let output = context(pixels)
    output.setFillColor(CGColor(gray: 1, alpha: 1))
    output.fill(CGRect(x: 0, y: 0, width: pixels, height: pixels))
    output.interpolationQuality = .high
    output.draw(source, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, output.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(destination), "Cannot write \(url.lastPathComponent)")
}

let data = try Data(contentsOf: catalog.appendingPathComponent("Contents.json"))
let contents = try JSONSerialization.jsonObject(with: data) as! [String: Any]
var written = Set<String>()
for entry in contents["images"] as! [[String: String]] {
    let filename = entry["filename"]!
    guard written.insert(filename).inserted else { continue }
    let points = Double(entry["size"]!.components(separatedBy: "x")[0])!
    let multiplier = Double(entry["scale"]!.dropLast())!
    writePNG(catalog.appendingPathComponent(filename), pixels: Int(points * multiplier))
}
print("Generated \(written.count) iOS icon files.")
