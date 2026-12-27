// Reads a screen recording and prints one tab-separated row per frame for timing the changes between the letters, the
// emoji panel and its search.
// Usage: swiftc -O film_frames.swift -o film_frames, then: film_frames <video> <screen width in points>
// Columns: time in seconds; the keyboard's top edge in points (the first row below 300 pt, in the middle column, that is
// not the app's white); the share of the keyboard's pixels (below 470 pt) that changed since the previous frame; the
// colours at the search field (300, 516), the results strip (201, 564), the panel's first key row (26, 585) and the
// letter ա (40, 700).
// With FRAMES=<folder> every frame is also written there as a JPEG at a third of its size, numbered by row.
import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

let arguments = CommandLine.arguments
guard arguments.count == 3, let screenWidth = Double(arguments[2]) else {
    FileHandle.standardError.write("usage: film_frames <video> <screen width in points>\n".data(using: .utf8)!)
    exit(2)
}
let framesFolder = ProcessInfo.processInfo.environment["FRAMES"].flatMap { $0.isEmpty ? nil : $0 }
let samplePoints: [(x: Double, y: Double)] = [(300, 516), (201, 564), (26, 585), (40, 700)]

func hex(_ colour: (Int, Int, Int)) -> String { String(format: "#%02X%02X%02X", colour.0, colour.1, colour.2) }

var previous: [UInt8] = []
print((["time", "keyboard_top", "changed_share"] + samplePoints.map { "at_\(Int($0.x))_\(Int($0.y))" }).joined(separator: "\t"))

let asset = AVURLAsset(url: URL(fileURLWithPath: arguments[1]))
guard let track = asset.tracks(withMediaType: .video).first, let reader = try? AVAssetReader(asset: asset) else {
    FileHandle.standardError.write("cannot read \(arguments[1])\n".data(using: .utf8)!)
    exit(1)
}
let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
reader.add(output)
reader.startReading()
var frameNumber = 0
while let sample = output.copyNextSampleBuffer() {
    guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
    frameNumber += 1
    CVPixelBufferLockBaseAddress(buffer, .readOnly)
    let pixels = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
    let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer), rowBytes = CVPixelBufferGetBytesPerRow(buffer)
    let scale = Double(width) / screenWidth
    func colour(_ x: Int, _ y: Int) -> (Int, Int, Int) {
        let offset = min(height - 1, max(0, y)) * rowBytes + min(width - 1, max(0, x)) * 4
        return (Int(pixels[offset + 2]), Int(pixels[offset + 1]), Int(pixels[offset]))
    }
    var keyboardTop = ""
    let middle = width / 2
    for y in Int(300 * scale)..<height {
        let (red, green, blue) = colour(middle, y)
        if 765 - red - green - blue > 12 {
            keyboardTop = String(format: "%.2f", Double(y) / scale)
            break
        }
    }
    var current: [UInt8] = []
    current.reserveCapacity(width * height / 16)
    for y in stride(from: Int(470 * scale), to: height, by: 4) {
        for x in stride(from: 0, to: width, by: 4) {
            let (red, green, blue) = colour(x, y)
            current.append(UInt8((red * 299 + green * 587 + blue * 114) / 1000))
        }
    }
    var changed = 0
    if previous.count == current.count {
        for index in 0..<current.count where abs(Int(current[index]) - Int(previous[index])) > 8 { changed += 1 }
    }
    let share = previous.count == current.count ? Double(changed) / Double(current.count) : 1
    previous = current
    var columns = [String(format: "%.4f", CMSampleBufferGetPresentationTimeStamp(sample).seconds), keyboardTop, String(format: "%.4f", share)]
    for point in samplePoints { columns.append(hex(colour(Int(point.x * scale), Int(point.y * scale)))) }
    print(columns.joined(separator: "\t"))
    if let framesFolder {
        // CoreGraphics on the processor: Core Image waits on a graphics card the builder lacks.
        let url = URL(fileURLWithPath: framesFolder).appendingPathComponent(String(format: "frame-%04d.jpg", frameNumber))
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        if let frame = CGContext(data: pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: rowBytes, space: space, bitmapInfo: info)?.makeImage(),
           let small = CGContext(data: nil, width: width / 3, height: height / 3, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info),
           let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
            small.interpolationQuality = .medium
            small.draw(frame, in: CGRect(x: 0, y: 0, width: width / 3, height: height / 3))
            if let image = small.makeImage() {
                CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.7] as CFDictionary)
                CGImageDestinationFinalize(destination)
            }
        }
    }
    CVPixelBufferUnlockBaseAddress(buffer, .readOnly)
}
