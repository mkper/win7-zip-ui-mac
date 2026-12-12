import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
let bitmap = CGImageAlphaInfo.premultipliedLast.rawValue

let variants = [
    ("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64),
    ("128x128", 128), ("128x128@2x", 256), ("256x256", 256),
    ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)
]

for (name, size) in variants {
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                            bytesPerRow: 0, space: colorSpace, bitmapInfo: bitmap)!
    let scale = CGFloat(size) / 1024
    context.scaleBy(x: scale, y: scale)
    let plate = CGPath(roundedRect: CGRect(x: 98, y: 98, width: 828, height: 828),
                       cornerWidth: 191, cornerHeight: 191, transform: nil)
    context.saveGState()
    context.addPath(plate)
    context.clip()
    let colors = [
        CGColor(red: 0.16, green: 0.61, blue: 0.49, alpha: 1),
        CGColor(red: 0.035, green: 0.30, blue: 0.24, alpha: 1)
    ]
    let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 210, y: 950), end: CGPoint(x: 815, y: 105),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    context.restoreGState()

    let lower = CGPath(roundedRect: CGRect(x: 265, y: 285, width: 494, height: 315),
                       cornerWidth: 57, cornerHeight: 57, transform: nil)
    context.addPath(lower)
    context.setFillColor(red: 0.78, green: 0.94, blue: 0.88, alpha: 1)
    context.fillPath()

    let lid = CGPath(roundedRect: CGRect(x: 236, y: 593, width: 552, height: 145),
                     cornerWidth: 49, cornerHeight: 49, transform: nil)
    context.addPath(lid)
    context.setFillColor(red: 0.95, green: 1, blue: 0.98, alpha: 1)
    context.fillPath()

    let handle = CGPath(roundedRect: CGRect(x: 426, y: 466, width: 172, height: 47),
                        cornerWidth: 23, cornerHeight: 23, transform: nil)
    context.addPath(handle)
    context.setFillColor(red: 0.075, green: 0.42, blue: 0.34, alpha: 1)
    context.fillPath()

    let url = output.appendingPathComponent("icon_\(name).png")
    let file = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(file, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(file), "Не удалось сохранить значок \(name)")
}
