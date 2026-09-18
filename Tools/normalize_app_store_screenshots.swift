import Foundation
import ImageIO
import UniformTypeIdentifiers

// XCTest stores landscape captures as portrait pixels plus an EXIF rotation.
// Apply that lossless rotation so App Store Connect receives landscape pixels.
let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    fatalError("Usage: swift Tools/normalize_app_store_screenshots.swift INPUT_DIRECTORY OUTPUT_DIRECTORY")
}
let input = URL(fileURLWithPath: arguments[1], isDirectory: true)
let output = URL(fileURLWithPath: arguments[2], isDirectory: true)
let manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: input.appendingPathComponent("manifest.json"))) as! [[String: Any]]
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for test in manifest {
    for attachment in test["attachments"] as! [[String: Any]] {
        let name = attachment["suggestedHumanReadableName"] as! String
        guard name.hasSuffix(".png"), let separator = name.range(of: "_0_") else { continue }
        let filename = String(name[..<separator.lowerBound]) + ".png"
        let sourceURL = input.appendingPathComponent(attachment["exportedFileName"] as! String)
        let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil)!
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)! as NSDictionary
        let width = properties[kCGImagePropertyPixelWidth] as! Int
        let height = properties[kCGImagePropertyPixelHeight] as! Int
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(width, height)
        ]
        let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)!
        precondition(image.width == max(width, height) && image.height == min(width, height))
        let destination = CGImageDestinationCreateWithURL(output.appendingPathComponent(filename) as CFURL,
                                                         UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: 1] as CFDictionary)
        precondition(CGImageDestinationFinalize(destination))
        print("\(filename): \(image.width)×\(image.height)")
    }
}
