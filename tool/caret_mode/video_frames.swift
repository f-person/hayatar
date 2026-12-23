// Reads a screen recording, or one screenshot (.png), and prints one tab-separated row per frame for measuring
// caret mode.
// Usage: swiftc -O video_frames.swift -o video_frames, then: video_frames <video> <screen width> <field top> <keys top> <keys bottom> [<x>,<y>]...
// Positions are in points. Columns: time in seconds; the caret (pixels of the caret's blue between the field
// top and the keys: count, then left edge, top, width, height in points); between keys top and keys bottom, the
// luminance (0 to 255) that the darkest 0.5% of pixels stay under and the one the brightest 0.5% stay over, which
// follow the key labels as they fade (dark labels in light appearance, bright ones in dark), and the two most
// frequent colours (key faces, then the background); then the colour at each given point.
// With FRAMES=<folder> every frame is also written there as a JPEG at a third of its size, numbered by row.
import AVFoundation
import CoreImage
import Foundation
import ImageIO

let arguments = CommandLine.arguments
guard arguments.count >= 6, let screenWidth = Double(arguments[2]), let fieldTop = Double(arguments[3]),
      let keysTop = Double(arguments[4]), let keysBottom = Double(arguments[5]) else {
    FileHandle.standardError.write("usage: video_frames <video or .png> <screen width> <field top> <keys top> <keys bottom> [<x>,<y>]...\n".data(using: .utf8)!)
    exit(2)
}
let samplePoints: [(x: Double, y: Double)] = arguments.dropFirst(6).map { text in
    let parts = text.split(separator: ",").compactMap { Double($0) }
    return (parts[0], parts[1])
}
let framesFolder = ProcessInfo.processInfo.environment["FRAMES"].flatMap { $0.isEmpty ? nil : $0 }
let imageContext = CIContext()

func hex(_ red: Int, _ green: Int, _ blue: Int) -> String { String(format: "#%02X%02X%02X", red, green, blue) }

print((["time", "caret_pixels", "caret_x", "caret_y", "caret_width", "caret_height", "darkest_luminance", "brightest_luminance", "frequent_colour", "second_colour"] + samplePoints.map { "at_\(Int($0.x))_\(Int($0.y))" }).joined(separator: "\t"))
/// Prints the row of one picture of the screen, given as BGRA bytes.
func printRow(time: Double, pixels: UnsafePointer<UInt8>, width: Int, height: Int, rowBytes: Int) {
    func colour(_ x: Int, _ y: Int) -> (red: Int, green: Int, blue: Int) {
        let offset = y * rowBytes + x * 4
        return (Int(pixels[offset + 2]), Int(pixels[offset + 1]), Int(pixels[offset]))
    }
    let scale = Double(width) / screenWidth
    func row(_ points: Double) -> Int { min(height - 1, max(0, Int(points * scale))) }

    var caretCount = 0, caretLeft = width, caretRight = -1, caretTop = height, caretBottom = -1
    for y in row(fieldTop)..<row(keysTop) {
        for x in 0..<width {
            let (red, green, blue) = colour(x, y)
            guard blue > 150, blue - red > 70, blue - green > 30 else { continue }
            caretCount += 1
            caretLeft = min(caretLeft, x); caretRight = max(caretRight, x); caretTop = min(caretTop, y); caretBottom = max(caretBottom, y)
        }
    }
    var luminanceCounts = [Int](repeating: 0, count: 256), colourCounts = [Int](repeating: 0, count: 1 << 24), total = 0
    for y in stride(from: row(keysTop), to: row(keysBottom), by: 2) {
        for x in stride(from: 0, to: width, by: 2) {
            let (red, green, blue) = colour(x, y)
            total += 1
            luminanceCounts[(red * 299 + green * 587 + blue * 114) / 1000] += 1
            colourCounts[red << 16 | green << 8 | blue] += 1
        }
    }
    var darkestLuminance = 0, seen = 0
    while darkestLuminance < 255, seen + luminanceCounts[darkestLuminance] < max(1, total / 200) {
        seen += luminanceCounts[darkestLuminance]
        darkestLuminance += 1
    }
    var brightestLuminance = 255
    seen = 0
    while brightestLuminance > 0, seen + luminanceCounts[brightestLuminance] < max(1, total / 200) {
        seen += luminanceCounts[brightestLuminance]
        brightestLuminance -= 1
    }
    var frequent = 0, second = 0
    for colour in 1..<colourCounts.count where colourCounts[colour] > colourCounts[second] {
        if colourCounts[colour] > colourCounts[frequent] { (frequent, second) = (colour, frequent) } else { second = colour }
    }
    let frequentColours = [frequent, second].map { hex($0 >> 16, $0 >> 8 & 0xFF, $0 & 0xFF) }
    var columns = [String(format: "%.4f", time), "\(caretCount)"]
    columns += caretCount > 0
        ? [caretLeft, caretTop, caretRight - caretLeft + 1, caretBottom - caretTop + 1].map { String(format: "%.2f", Double($0) / scale) }
        : ["", "", "", ""]
    columns += ["\(darkestLuminance)", "\(brightestLuminance)"]
    columns += frequentColours
    for point in samplePoints {
        let (red, green, blue) = colour(min(width - 1, Int(point.x * scale)), row(point.y))
        columns.append(hex(red, green, blue))
    }
    print(columns.joined(separator: "\t"))
}

if arguments[1].hasSuffix(".png") {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: arguments[1]) as CFURL, nil),
          let picture = CGImageSourceCreateImageAtIndex(source, 0, nil),
          let drawing = CGContext(
              data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: picture.width * 4,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {
        FileHandle.standardError.write("cannot read \(arguments[1])\n".data(using: .utf8)!)
        exit(1)
    }
    drawing.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
    printRow(time: 0, pixels: drawing.data!.assumingMemoryBound(to: UInt8.self), width: picture.width, height: picture.height, rowBytes: drawing.bytesPerRow)
    exit(0)
}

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
    defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
    printRow(
        time: CMSampleBufferGetPresentationTimeStamp(sample).seconds,
        pixels: CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self),
        width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer), rowBytes: CVPixelBufferGetBytesPerRow(buffer))
    if let framesFolder {
        let image = CIImage(cvPixelBuffer: buffer).transformed(by: CGAffineTransform(scaleX: 1.0 / 3, y: 1.0 / 3))
        let url = URL(fileURLWithPath: framesFolder).appendingPathComponent(String(format: "frame-%04d.jpg", frameNumber))
        try? imageContext.writeJPEGRepresentation(of: image, to: url, colorSpace: CGColorSpaceCreateDeviceRGB())
    }
}
