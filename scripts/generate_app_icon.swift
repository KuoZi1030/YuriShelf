#!/usr/bin/env swift
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// 規格 2.2：App Icon
// - 圖案：百合花植物線描（花瓣、雄蕊、枝條齊全，必須明確為百合花）
// - 風格：現代簡約風、線條偏粗（小尺寸清晰可辨）
// - 配色：深暖灰底（#1C191A）＋低飽和玫瑰粉線條（#D88C9A）

let size = 1024
let width = size
let height = size
let colorSpace = CGColorSpaceCreateDeviceRGB()
let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

guard let ctx = CGContext(
    data: nil,
    width: width,
    height: height,
    bitsPerComponent: 8,
    bytesPerRow: width * 4,
    space: colorSpace,
    bitmapInfo: bitmapInfo
) else {
    fputs("Failed to create CGContext\n", stderr)
    exit(1)
}

// 座標系轉為 top-left 原點，方便精準繪製植物比例
ctx.translateBy(x: 0, y: CGFloat(height))
ctx.scaleBy(x: 1, y: -1)
ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)

// 1. 深暖灰背景（帶極柔和放射層次，仍維持深暖灰主調）
let bgTop = CGColor(red: 0.125, green: 0.112, blue: 0.116, alpha: 1.0)     // #201C1D
let bgBottom = CGColor(red: 0.098, green: 0.088, blue: 0.092, alpha: 1.0)  // #191617
if let grad = CGGradient(colorsSpace: colorSpace, colors: [bgTop, bgBottom] as CFArray, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: CGFloat(height)), options: [])
}

let rosePink = CGColor(red: 0.855, green: 0.561, blue: 0.616, alpha: 1.0)    // #DA8F9D
let softRose = CGColor(red: 0.855, green: 0.561, blue: 0.616, alpha: 0.72)
let fillTint = CGColor(red: 0.855, green: 0.561, blue: 0.616, alpha: 0.07)

ctx.setStrokeColor(rosePink)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)

// 花心定位（略偏中上，讓下方枝條與兩片長葉自然伸展）
let cx: CGFloat = 530
let cy: CGFloat = 460

// 2. 枝條（由花托優雅彎曲向下延伸）
ctx.setLineWidth(30)
let stem = CGMutablePath()
stem.move(to: CGPoint(x: 492, y: 530))
stem.addCurve(
    to: CGPoint(x: 378, y: 882),
    control1: CGPoint(x: 455, y: 650),
    control2: CGPoint(x: 410, y: 760)
)
ctx.addPath(stem)
ctx.strokePath()

// 左葉（百合特有的披針形長葉）
ctx.setLineWidth(26)
let leftLeaf = CGMutablePath()
leftLeaf.move(to: CGPoint(x: 446, y: 676))
leftLeaf.addCurve(
    to: CGPoint(x: 204, y: 616),
    control1: CGPoint(x: 360, y: 642),
    control2: CGPoint(x: 274, y: 616)
)
leftLeaf.addCurve(
    to: CGPoint(x: 432, y: 730),
    control1: CGPoint(x: 272, y: 706),
    control2: CGPoint(x: 358, y: 738)
)
ctx.saveGState()
ctx.addPath(leftLeaf)
ctx.setFillColor(fillTint)
ctx.fillPath()
ctx.restoreGState()
ctx.addPath(leftLeaf)
ctx.strokePath()

// 右葉（優雅向右上方伸展）
let rightLeaf = CGMutablePath()
rightLeaf.move(to: CGPoint(x: 422, y: 766))
rightLeaf.addCurve(
    to: CGPoint(x: 726, y: 742),
    control1: CGPoint(x: 536, y: 726),
    control2: CGPoint(x: 640, y: 722)
)
rightLeaf.addCurve(
    to: CGPoint(x: 406, y: 816),
    control1: CGPoint(x: 636, y: 834),
    control2: CGPoint(x: 514, y: 838)
)
ctx.saveGState()
ctx.addPath(rightLeaf)
ctx.setFillColor(fillTint)
ctx.fillPath()
ctx.restoreGState()
ctx.addPath(rightLeaf)
ctx.strokePath()

// 輔助函式：繪製單片百合花瓣（細長尖端、微外翻輪廓）
func drawLilyPetal(angleDeg: CGFloat, length: CGFloat, width: CGFloat, lineWidth: CGFloat, isInner: Bool) {
    ctx.saveGState()
    ctx.translateBy(x: cx, y: cy)
    ctx.rotate(by: angleDeg * .pi / 180.0)

    let path = CGMutablePath()
    path.move(to: CGPoint(x: 0, y: 0))
    path.addCurve(
        to: CGPoint(x: 0, y: -length),
        control1: CGPoint(x: -width * 0.95, y: -length * 0.30),
        control2: CGPoint(x: -width * 0.72, y: -length * 0.78)
    )
    path.addCurve(
        to: CGPoint(x: 0, y: 0),
        control1: CGPoint(x: width * 0.72, y: -length * 0.78),
        control2: CGPoint(x: width * 0.95, y: -length * 0.30)
    )
    path.closeSubpath()

    // 內層花瓣以背景色遮擋外層交界，線稿更乾淨立體
    if isInner {
        ctx.addPath(path)
        ctx.setFillColor(bgTop)
        ctx.fillPath()
    }
    ctx.addPath(path)
    ctx.setFillColor(fillTint)
    ctx.fillPath()

    ctx.addPath(path)
    ctx.setStrokeColor(rosePink)
    ctx.setLineWidth(lineWidth)
    ctx.strokePath()

    // 中央花脈（細緻微短）
    let vein = CGMutablePath()
    vein.move(to: CGPoint(x: 0, y: -length * 0.14))
    vein.addLine(to: CGPoint(x: 0, y: -length * 0.66))
    ctx.addPath(vein)
    ctx.setStrokeColor(softRose)
    ctx.setLineWidth(12)
    ctx.strokePath()

    ctx.restoreGState()
}

// 3. 百合六瓣：先畫外輪三瓣，再畫內輪三瓣（標準百合六瓣結構，呈優雅綻放姿態）
// 外輪 3 瓣
drawLilyPetal(angleDeg: -102, length: 288, width: 92, lineWidth: 26, isInner: false)
drawLilyPetal(angleDeg: 18,   length: 305, width: 96, lineWidth: 26, isInner: false)
drawLilyPetal(angleDeg: 138,  length: 268, width: 88, lineWidth: 26, isInner: false)

// 內輪 3 瓣（較大較飽滿，覆於外輪之前）
drawLilyPetal(angleDeg: -42,  length: 325, width: 108, lineWidth: 28, isInner: true)
drawLilyPetal(angleDeg: 78,   length: 308, width: 102, lineWidth: 28, isInner: true)
drawLilyPetal(angleDeg: -162, length: 274, width: 94,  lineWidth: 28, isInner: true)

// 4. 花心小底，突顯百合標誌性的長雄蕊與花藥
ctx.saveGState()
ctx.setFillColor(bgTop)
ctx.fillEllipse(in: CGRect(x: cx - 34, y: cy - 34, width: 68, height: 68))
ctx.restoreGState()

// 5. 百合雄蕊（4 根優雅彎曲花絲 + 橢圓花藥，落點避開鄰近花瓣邊框）
func drawStamen(endX: CGFloat, endY: CGFloat, ctrlX: CGFloat, ctrlY: CGFloat, antherAngleDeg: CGFloat) {
    let filament = CGMutablePath()
    filament.move(to: CGPoint(x: cx, y: cy))
    filament.addQuadCurve(to: CGPoint(x: endX, y: endY), control: CGPoint(x: ctrlX, y: ctrlY))
    ctx.addPath(filament)
    ctx.setStrokeColor(rosePink)
    ctx.setLineWidth(14)
    ctx.strokePath()

    // 橢圓花藥（帶背景微描邊避免與花脈黏在一起）
    ctx.saveGState()
    ctx.translateBy(x: endX, y: endY)
    ctx.rotate(by: antherAngleDeg * .pi / 180.0)
    let outerRect = CGRect(x: -30, y: -15, width: 60, height: 30)
    ctx.addPath(CGPath(roundedRect: outerRect, cornerWidth: 15, cornerHeight: 15, transform: nil))
    ctx.setFillColor(bgTop)
    ctx.fillPath()
    let antherRect = CGRect(x: -24, y: -10, width: 48, height: 20)
    ctx.addPath(CGPath(roundedRect: antherRect, cornerWidth: 10, cornerHeight: 10, transform: nil))
    ctx.setFillColor(rosePink)
    ctx.fillPath()
    ctx.restoreGState()
}

drawStamen(endX: 432, endY: 288, ctrlX: 472, ctrlY: 368, antherAngleDeg: -38)
drawStamen(endX: 576, endY: 256, ctrlX: 556, ctrlY: 344, antherAngleDeg: 18)
drawStamen(endX: 696, endY: 350, ctrlX: 626, ctrlY: 392, antherAngleDeg: 38)
drawStamen(endX: 378, endY: 404, ctrlX: 444, ctrlY: 422, antherAngleDeg: -72)

// 花心核心小圓點
ctx.setFillColor(rosePink)
ctx.fillEllipse(in: CGRect(x: cx - 16, y: cy - 16, width: 32, height: 32))

// 輸出 PNG
guard let image = ctx.makeImage() else {
    fputs("Failed to make CGImage\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "YuriShelfApp/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
let outputURL = URL(fileURLWithPath: outputPath)
try? FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)

guard let dest = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
    fputs("Failed to create image destination\n", stderr)
    exit(1)
}
CGImageDestinationAddImage(dest, image, nil)
if !CGImageDestinationFinalize(dest) {
    fputs("Failed to write PNG\n", stderr)
    exit(1)
}
print("Generated App Icon at: \(outputURL.path)")
