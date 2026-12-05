// アプリのアイコン（1024×1024 の PNG）を描く。使い方: swift scripts/make-icon.swift <出力先.png>
// ダーク HUD 調の背景に、再生ボタンと下部のシークバーを描く。
import AppKit

let size = 1024.0
let output = CommandLine.arguments[1]

func color(_ hex: Int, _ alpha: Double = 1) -> CGColor {
  CGColor(
    srgbRed: Double((hex >> 16) & 0xff) / 255,
    green: Double((hex >> 8) & 0xff) / 255,
    blue: Double(hex & 0xff) / 255,
    alpha: alpha)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(
  data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0, space: space,
  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

// macOS のアイコンの形（角の丸い四角。周りに余白を空ける）。
let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
let platePath = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)

// 外側の影。
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -14), blur: 32, color: color(0x000000, 0.5))
context.addPath(platePath)
context.setFillColor(color(0x0D111C))
context.fillPath()
context.restoreGState()

// プレート内部。
context.saveGState()
context.addPath(platePath)
context.clip()

// 地のグラデーション（ダーク HUD 調の深いミッドナイトブルー）。
let bgGradient = CGGradient(
  colorsSpace: space,
  colors: [color(0x1E2640), color(0x0B0F1A)] as CFArray,
  locations: [0, 1])!
context.drawLinearGradient(
  bgGradient,
  start: CGPoint(x: plate.minX, y: plate.maxY),
  end: CGPoint(x: plate.maxX, y: plate.minY),
  options: [])

// 中央奥のやわらかいアンビエントグロウ。
let glowGradient = CGGradient(
  colorsSpace: space,
  colors: [color(0x38BDF8, 0.30), color(0x6366F1, 0.14), color(0x0B0F1A, 0.0)] as CFArray,
  locations: [0, 0.45, 1])!
context.drawRadialGradient(
  glowGradient,
  startCenter: CGPoint(x: 512, y: 565), startRadius: 20,
  endCenter: CGPoint(x: 512, y: 565), endRadius: 360,
  options: [])

// 薄いガラス縁取り。
context.addPath(platePath)
context.setStrokeColor(color(0xFFFFFF, 0.14))
context.setLineWidth(6)
context.strokePath()

// 中央の再生ボタン（外側のリング）。
let center = CGPoint(x: 512, y: 565)
let ringRadius = 185.0
let ringRect = CGRect(
  x: center.x - ringRadius, y: center.y - ringRadius,
  width: ringRadius * 2, height: ringRadius * 2)

context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -12), blur: 34, color: color(0x000000, 0.45))
context.setFillColor(color(0xFFFFFF, 0.08))
context.fillEllipse(in: ringRect)
context.restoreGState()

// リングのグラデーション枠線。
context.saveGState()
let ringPath = CGMutablePath()
ringPath.addEllipse(in: ringRect)
let strokedRing = ringPath.copy(strokingWithWidth: 16, lineCap: .round, lineJoin: .round, miterLimit: 10)
context.addPath(strokedRing)
context.clip()
let accentGradient = CGGradient(
  colorsSpace: space,
  colors: [color(0x38BDF8), color(0x818CF8)] as CFArray,
  locations: [0, 1])!
context.drawLinearGradient(
  accentGradient,
  start: CGPoint(x: ringRect.minX, y: ringRect.maxY),
  end: CGPoint(x: ringRect.maxX, y: ringRect.minY),
  options: [])
context.restoreGState()

// 角丸の再生トライアングル（光学的に中央に見えるよう少し右にオフセット）。
let p1 = CGPoint(x: center.x - 56, y: center.y + 88)
let p2 = CGPoint(x: center.x - 56, y: center.y - 88)
let p3 = CGPoint(x: center.x + 96, y: center.y)
let triPath = CGMutablePath()
let cornerRadius = 22.0
triPath.move(to: CGPoint(x: (p1.x + p2.x) / 2, y: (p1.y + p2.y) / 2))
triPath.addArc(tangent1End: p1, tangent2End: p3, radius: cornerRadius)
triPath.addArc(tangent1End: p3, tangent2End: p2, radius: cornerRadius)
triPath.addArc(tangent1End: p2, tangent2End: p1, radius: cornerRadius)
triPath.closeSubpath()

context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -8), blur: 20, color: color(0x38BDF8, 0.45))
context.addPath(triPath)
context.clip()
let playGradient = CGGradient(
  colorsSpace: space,
  colors: [color(0xFFFFFF), color(0xDBEAFE)] as CFArray,
  locations: [0, 1])!
context.drawLinearGradient(
  playGradient,
  start: CGPoint(x: center.x, y: center.y + 90),
  end: CGPoint(x: center.x, y: center.y - 90),
  options: [])
context.restoreGState()

// 下部のミニマル HUD コントロールバー。
let hudRect = CGRect(x: 196, y: 196, width: 632, height: 84)
let hudPath = CGPath(roundedRect: hudRect, cornerWidth: 42, cornerHeight: 42, transform: nil)
context.addPath(hudPath)
context.setFillColor(color(0x000000, 0.48))
context.fillPath()
context.addPath(hudPath)
context.setStrokeColor(color(0xFFFFFF, 0.14))
context.setLineWidth(3)
context.strokePath()

// シークバーのトラック。
let trackY = hudRect.midY - 7
let trackRect = CGRect(x: 244, y: trackY, width: 536, height: 14)
let trackPath = CGPath(roundedRect: trackRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
context.addPath(trackPath)
context.setFillColor(color(0xFFFFFF, 0.22))
context.fillPath()

// シークバーの進捗（約 42%）。
let progressWidth = 230.0
let progressRect = CGRect(x: trackRect.minX, y: trackY, width: progressWidth, height: 14)
let progressPath = CGPath(roundedRect: progressRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
context.saveGState()
context.addPath(progressPath)
context.clip()
context.drawLinearGradient(
  accentGradient,
  start: CGPoint(x: progressRect.minX, y: progressRect.midY),
  end: CGPoint(x: progressRect.maxX, y: progressRect.midY),
  options: [])
context.restoreGState()

// シークバーのノブ。
let knobCenter = CGPoint(x: trackRect.minX + progressWidth, y: hudRect.midY)
let knobRadius = 19.0
let knobRect = CGRect(
  x: knobCenter.x - knobRadius, y: knobCenter.y - knobRadius,
  width: knobRadius * 2, height: knobRadius * 2)
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: color(0x000000, 0.5))
context.setFillColor(color(0xFFFFFF))
context.fillEllipse(in: knobRect)
context.restoreGState()

context.restoreGState()

let image = context.makeImage()!
let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
try! png.write(to: URL(fileURLWithPath: output))
