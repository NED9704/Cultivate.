// Renders Cultivate.'s app icon and splash images with the logo font and a
// melting chocolate-milk syrup over the letters.
// Usage (run from the project folder):
//   swift scripts/render-brand.swift icon   <out.png> <bg> <letter> <dot> [size]
//   swift scripts/render-brand.swift splash <out.png> <letter> <dot> [width] [progress 0…1]
//   swift scripts/render-brand.swift frames <outDir>  <letter> <dot> [width] [count]
// Colours are hex like #261505. Icons are square with no transparency (Apple
// rounds the corners itself); splash images have a transparent background.
// "frames" writes splash-drip-00.png … for the animated splash (frame 0 = no syrup).
import AppKit
import CoreText

let fontPath = "node_modules/@expo-google-fonts/bagel-fat-one/400Regular/BagelFatOne_400Regular.ttf"
var fontError: Unmanaged<CFError>?
CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: fontPath) as CFURL, .process, &fontError)

/// Flat chocolate-milk syrup colour (matte, no gloss).
let SYRUP_COLOR = "#7A4B30"
/// How bright the shine on the syrup is (0 = none, 1 = pure white).
let SHINE_OPACITY: CGFloat = 0.45
/// How much further down the syrup reaches on the app icon's "C" than on the splash wordmark.
let ICON_DRIP_DEPTH: CGFloat = 1.7

func color(_ hex: String) -> NSColor {
  let h = hex.replacingOccurrences(of: "#", with: "")
  let v = UInt32(h, radix: 16) ?? 0
  return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                 blue: CGFloat(v & 0xFF) / 255, alpha: 1)
}

func wordmark(_ text: String, size: CGFloat, letter: NSColor, dot: NSColor) -> NSAttributedString {
  let font = NSFont(name: "BagelFatOne-Regular", size: size) ?? NSFont.boldSystemFont(ofSize: size)
  let s = NSMutableAttributedString(string: text + ".", attributes: [.font: font, .foregroundColor: letter])
  s.addAttribute(.foregroundColor, value: dot, range: NSRange(location: text.count, length: 1))
  return s
}

/// Draws `str` centred on its visible ink (not the font's line box), so it looks optically centred,
/// then the syrup over its letters and the dot at `progress` (0 = none, 1 = fully settled).
func drawCentred(_ str: NSAttributedString, in rect: NSRect, progress: CGFloat, depthScale: CGFloat = 1) {
  let line = CTLineCreateWithAttributedString(str)
  let ink = CTLineGetImageBounds(line, nil)
  let ctx = NSGraphicsContext.current!.cgContext
  let origin = CGPoint(x: rect.midX - ink.width / 2 - ink.minX, y: rect.midY - ink.height / 2 - ink.minY)
  ctx.textPosition = origin
  CTLineDraw(line, ctx)
  if progress > 0 {
    drawSyrup(line: line, origin: origin, glyphCount: str.length, progress: progress, depthScale: depthScale, ctx: ctx)
  }
}

/// Outlines of the first `count` glyphs of a line, one per glyph.
func letterPaths(_ line: CTLine, origin: CGPoint, count: Int) -> [CGPath] {
  var paths: [CGPath] = []
  var done = 0
  for run in CTLineGetGlyphRuns(line) as! [CTRun] {
    let attrs = CTRunGetAttributes(run) as NSDictionary
    let font = attrs[kCTFontAttributeName as String] as! CTFont
    let n = CTRunGetGlyphCount(run)
    var glyphs = [CGGlyph](repeating: 0, count: n)
    var positions = [CGPoint](repeating: .zero, count: n)
    CTRunGetGlyphs(run, CFRange(location: 0, length: n), &glyphs)
    CTRunGetPositions(run, CFRange(location: 0, length: n), &positions)
    for i in 0..<n where done < count {
      if let g = CTFontCreatePathForGlyph(font, glyphs[i], nil) {
        var t = CGAffineTransform(translationX: origin.x + positions[i].x, y: origin.y + positions[i].y)
        if let placed = g.copy(using: &t) { paths.append(placed) }
      }
      done += 1
    }
  }
  return paths
}

// Easing for a natural pour.
func clamp(_ v: CGFloat) -> CGFloat { min(max(v, 0), 1) }
func easeOut(_ t: CGFloat) -> CGFloat { 1 - pow(1 - t, 3) }
/// Goes slightly past 1 and settles back, like syrup stretching then settling.
func easeOutBack(_ t: CGFloat) -> CGFloat {
  let c1: CGFloat = 1.4, c3 = c1 + 1
  return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
}

/// Chocolate-milk syrup over the top of each letter and the final dot, with a smooth
/// wavy lower edge. Clipped to the shapes so the text stays crisp and readable.
/// The pour sweeps left to right: each glyph starts a little after the one before.
/// Only the first letter (the "C") gets a glint of shine.
func drawSyrup(line: CTLine, origin: CGPoint, glyphCount: Int, progress p: CGFloat, depthScale: CGFloat = 1,
               ctx: CGContext) {
  let glyphs = letterPaths(line, origin: origin, count: glyphCount)
  guard let dot = glyphs.last, glyphs.count >= 2 else { return }
  let letters = Array(glyphs.dropLast())
  // One size for every letter, from the tallest, so the waves match across the word.
  let h = letters.reduce(CGFloat(0)) { max($0, $1.boundingBoxOfPath.height) }
  // How far each wave hangs below the coat (× size).
  let depths: [CGFloat] = [0.15, 0.27, 0.11, 0.22, 0.31, 0.14, 0.24, 0.18]
  let n = CGFloat(max(glyphs.count - 1, 1))
  for (index, glyph) in glyphs.enumerated() {
    let isDot = index == glyphs.count - 1
    let delay = 0.25 * CGFloat(index) / n
    let q = clamp((p - delay) / 0.75)                // this glyph's own 0…1
    let coat = easeOut(clamp(q / 0.5))               // syrup spreads over the top first…
    let drip = q <= 0.3 ? 0 : easeOutBack(clamp((q - 0.3) / 0.7)) // …then the waves stretch down
    guard coat > 0 else { continue }
    if isDot {
      // The dot is much smaller than the letters: scale its coat and waves to the dot itself.
      drawSyrupCoat(on: dot, size: dot.boundingBoxOfPath.height * 1.6, depths: depths, offset: index * 3,
                    coat: coat, drip: drip, glint: false, ctx: ctx)
    } else {
      drawSyrupCoat(on: glyph, size: h, depths: depths, offset: index * 3, coat: coat * depthScale, drip: drip,
                    glint: index == 0, ctx: ctx)
    }
  }
}

func drawSyrupCoat(on letter: CGPath, size h: CGFloat, depths: [CGFloat], offset: Int,
                   coat: CGFloat, drip: CGFloat, glint: Bool, ctx: CGContext) {
  let box = letter.boundingBoxOfPath
  let coatBottom = box.maxY - h * 0.20 * coat   // where the solid coat ends, from this letter's top
  let waveWidth = h * 0.84                       // wide waves = gentle, rounded drips

  // Solid coat whose lower edge is a smooth sine-like wave (right to left).
  // Each wave is a full cosine period, so it leaves and meets the coat line flat:
  // the joins between waves are rounded, never pointy.
  let syrup = CGMutablePath()
  syrup.move(to: CGPoint(x: box.minX - h, y: box.maxY + h))
  syrup.addLine(to: CGPoint(x: box.maxX + h, y: box.maxY + h))
  syrup.addLine(to: CGPoint(x: box.maxX + h, y: coatBottom))
  let start = box.maxX + waveWidth * (0.2 + 0.25 * CGFloat(offset % 3))
  let end = box.minX - waveWidth
  let step = max(h / 200, 0.5)
  var x = start
  while x >= end {
    let along = (start - x) / waveWidth             // how many waves from the start
    let wave = Int(along)
    let t = along - CGFloat(wave)                   // 0…1 within this wave
    let depth = h * depths[(offset + wave) % depths.count] * drip
    let y = coatBottom - depth * (1 - cos(2 * .pi * t)) / 2
    syrup.addLine(to: CGPoint(x: x, y: y))
    x -= step
  }
  syrup.addLine(to: CGPoint(x: box.minX - h, y: coatBottom))
  syrup.closeSubpath()

  // Shine: one short glint near the top-left of the letter, following the
  // curve of its top edge, like light catching the chocolate coat.
  let shine = CGMutablePath()
  let bw = box.width
  let glintLength = min(h * 0.075, bw * 0.35)
  let centreX = bw < h * 0.35 ? box.midX : box.minX + bw * 0.30
  let inset = h * 0.065                            // how far below the letter's top edge
  /// Top edge of the letter at x (scanning down from the top of its box).
  func topY(_ x: CGFloat) -> CGFloat? {
    var y = box.maxY
    while y > box.minY {
      if letter.contains(CGPoint(x: x, y: y)) {
        // Refine between the last outside point and this inside point, for a smooth edge.
        var outside = y + max(h / 300, 0.5), inside = y
        for _ in 0..<12 {
          let m = (outside + inside) / 2
          if letter.contains(CGPoint(x: x, y: m)) { inside = m } else { outside = m }
        }
        return inside
      }
      y -= max(h / 300, 0.5)
    }
    return nil
  }
  if glint {
    // Follow the edge: sample the top edge densely, then push each point `inset`
    // straight inward (perpendicular to the edge), so the glint runs parallel to
    // the curve. Keep a piece of `glintLength` (measured along it), centred on centreX.
    let span = glintLength * 1.5
    let step = max(h / 400, 0.25)
    var edge: [CGPoint] = []
    var x = centreX - span
    while x <= centreX + span {
      if let y = topY(x) { edge.append(CGPoint(x: x, y: y)) }
      x += step
    }
    var inner: [CGPoint] = []
    let k = 8                                         // look a little either side for a steady direction
    for i in 1..<max(edge.count - 1, 1) {
      let a = edge[max(i - k, 0)], b = edge[min(i + k, edge.count - 1)]
      let tx = b.x - a.x, ty = b.y - a.y
      let len = max(hypot(tx, ty), 0.0001)
      var nx = ty / len, ny = -tx / len                // perpendicular to the edge…
      if ny > 0 { nx = -nx; ny = -ny }                 // …pointing into the letter (down)
      inner.append(CGPoint(x: edge[i].x + nx * inset, y: edge[i].y + ny * inset))
    }
    if inner.count > 2 {
      // Arc length along the inner curve, and where centreX falls on it.
      var along: [CGFloat] = [0]
      for i in 1..<inner.count { along.append(along[i - 1] + hypot(inner[i].x - inner[i - 1].x, inner[i].y - inner[i - 1].y)) }
      let mid = inner.indices.min(by: { abs(edge[$0 + 1].x - centreX) < abs(edge[$1 + 1].x - centreX) }) ?? inner.count / 2
      let from = along[mid] - glintLength / 2, to = along[mid] + glintLength / 2
      let piece = inner.indices.filter { along[$0] >= from && along[$0] <= to }.map { inner[$0] }
      if let first = piece.first {
        shine.move(to: first)
        for p in piece.dropFirst() { shine.addLine(to: p) }
      }
    }
  }

  ctx.saveGState()
  ctx.addPath(letter)
  ctx.clip()
  ctx.addPath(syrup)
  ctx.setFillColor(color(SYRUP_COLOR).cgColor)
  ctx.fillPath()
  // Keep the shine inside the syrup (and the letter).
  ctx.addPath(syrup)
  ctx.clip()
  ctx.addPath(shine)
  ctx.setStrokeColor(NSColor(white: 1, alpha: SHINE_OPACITY).cgColor)
  ctx.setLineWidth(h * 0.035)
  ctx.setLineCap(.round)
  ctx.strokePath()
  ctx.restoreGState()
}

/// `opaque`: no transparency channel at all (Apple rejects app icons that have one).
func render(width: Int, height: Int, to path: String, opaque: Bool = false, draw: (NSRect) -> Void) {
  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                             samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
  draw(NSRect(x: 0, y: 0, width: width, height: height))
  NSGraphicsContext.restoreGraphicsState()
  let url = URL(fileURLWithPath: path)
  if opaque {
    // Copy into an RGB image with no alpha channel, then save that.
    let rgb = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    rgb.draw(rep.cgImage!, in: CGRect(x: 0, y: 0, width: width, height: height))
    let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, rgb.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
  } else {
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
  }
}

/// The splash wordmark: "Cultivate." on a transparent background, 10:3.
func renderSplash(to path: String, letter: String, dot: String, width: Int, progress: CGFloat) {
  let height = Int(Double(width) * 0.3)
  render(width: width, height: height, to: path) { rect in
    NSColor.clear.setFill(); rect.fill()
    drawCentred(wordmark("Cultivate", size: CGFloat(width) * 0.17, letter: color(letter), dot: color(dot)),
                in: rect, progress: progress)
  }
}

// DM Sans for social-media text (same body font as the app).
for weight in ["400Regular/DMSans_400Regular", "700Bold/DMSans_700Bold"] {
  let url = URL(fileURLWithPath: "node_modules/@expo-google-fonts/dm-sans/\(weight).ttf")
  CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
}

/// One line of DM Sans text, centred horizontally with its baseline at `y`.
func drawLine(_ text: String, y: CGFloat, size: CGFloat, bold: Bool, hex: String, width: CGFloat, tracking: CGFloat = 0) {
  let font = NSFont(name: bold ? "DMSans-Bold" : "DMSans-Regular", size: size) ?? NSFont.systemFont(ofSize: size)
  let str = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color(hex), .kern: tracking])
  let line = CTLineCreateWithAttributedString(str)
  let w = CTLineGetTypographicBounds(line, nil, nil, nil)
  let ctx = NSGraphicsContext.current!.cgContext
  ctx.textPosition = CGPoint(x: (width - CGFloat(w)) / 2, y: y)
  CTLineDraw(line, ctx)
}

/// One line of DM Sans text, starting at x with its baseline at y.
func drawLineLeft(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat, bold: Bool, hex: String) {
  let font = NSFont(name: bold ? "DMSans-Bold" : "DMSans-Regular", size: size) ?? NSFont.systemFont(ofSize: size)
  let line = CTLineCreateWithAttributedString(
    NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color(hex)]))
  let ctx = NSGraphicsContext.current!.cgContext
  ctx.textPosition = CGPoint(x: x, y: y)
  CTLineDraw(line, ctx)
}

/// Instagram post 2, 1080×1350: "My notes app was full of lists." → "So I made one cozy shelf".
func renderOrigin(to path: String) {
  let w: CGFloat = 1080, h: CGFloat = 1350
  render(width: Int(w), height: Int(h), to: path, opaque: true) { rect in
    color("#261505").setFill(); rect.fill()
    drawLine("My notes app was", y: h - 170, size: 64, bold: true, hex: "#E6D5BE", width: w)
    drawLine("full of lists.", y: h - 250, size: 64, bold: true, hex: "#E6D5BE", width: w)

    // A creme card like a notes app: to-get-to notes mixed in with everyday ones.
    let card = NSRect(x: 150, y: 440, width: w - 300, height: 560)
    color("#FBF4E9").setFill()
    NSBezierPath(roundedRect: card, xRadius: 34, yRadius: 34).fill()
    let left = card.minX + 56
    var y = card.maxY - 84
    drawLineLeft("Notes", x: left, y: y, size: 38, bold: true, hex: "#2E1A06")
    y -= 74
    let notes = ["Groceries list", "Books to read", "Birthday gift ideas", "Movies to watch",
                 "Packing list", "Series to watch"]
    for (i, note) in notes.enumerated() {
      drawLineLeft(note, x: left, y: y, size: 32, bold: false, hex: "#4A2E1C")
      if i < notes.count - 1 {
        // Thin separator line between notes, like a notes app.
        color("#E6D5BE").setFill()
        NSRect(x: left, y: y - 24, width: card.width - 112, height: 2).fill()
      }
      y -= 62
    }
    drawLineLeft("…and 40 more", x: left, y: y - 4, size: 28, bold: false, hex: "#6B4532")

    drawLine("So I made one cozy shelf", y: 335, size: 46, bold: false, hex: "#E6D5BE", width: w)
    drawLine("for all of them.", y: 275, size: 46, bold: false, hex: "#E6D5BE", width: w)
    let markRect = NSRect(x: 300, y: 75, width: w - 600, height: 150)
    drawCentred(wordmark("Cultivate", size: 92, letter: color("#E6D5BE"), dot: color("#D9781F")),
                in: markRect, progress: 1)
  }
}

/// Instagram "coming soon" teaser, 1080×1350 (4:5 portrait), dark chocolate background.
func renderTeaser(to path: String) {
  let w = 1080, h = 1350
  render(width: w, height: h, to: path, opaque: true) { rect in
    color("#261505").setFill(); rect.fill()
    // Wordmark with the chocolate-milk drip, a little above the middle.
    let markRect = NSRect(x: 90, y: CGFloat(h) * 0.50, width: CGFloat(w) - 180, height: 280)
    drawCentred(wordmark("Cultivate", size: 172, letter: color("#E6D5BE"), dot: color("#D9781F")),
                in: markRect, progress: 1)
    drawLine("Your cozy shelf of", y: CGFloat(h) * 0.40, size: 50, bold: false, hex: "#E6D5BE", width: CGFloat(w))
    drawLine("books, movies and series.", y: CGFloat(h) * 0.40 - 66, size: 50, bold: false, hex: "#E6D5BE", width: CGFloat(w))
    drawLine("COMING SOON TO THE APP STORE", y: CGFloat(h) * 0.12, size: 30, bold: true, hex: "#D9781F",
             width: CGFloat(w), tracking: 3)
  }
}

let a = CommandLine.arguments
switch a.count > 1 ? a[1] : "" {
case "origin" where a.count >= 3:
  renderOrigin(to: a[2])
  print("origin → \(a[2])")
case "teaser" where a.count >= 3:
  renderTeaser(to: a[2])
  print("teaser → \(a[2])")
case "icon" where a.count >= 6:
  let size = a.count > 6 ? Int(a[6])! : 1024
  render(width: size, height: size, to: a[2], opaque: true) { rect in
    color(a[3]).setFill(); rect.fill()
    drawCentred(wordmark("C", size: CGFloat(size) * 0.62, letter: color(a[4]), dot: color(a[5])),
                in: rect, progress: 1, depthScale: ICON_DRIP_DEPTH)
  }
  print("icon → \(a[2])")
case "splash" where a.count >= 5:
  let width = a.count > 5 ? Int(a[5])! : 1200
  let progress = a.count > 6 ? CGFloat(Double(a[6])!) : 1
  renderSplash(to: a[2], letter: a[3], dot: a[4], width: width, progress: progress)
  print("splash → \(a[2])")
case "frames" where a.count >= 5:
  let width = a.count > 5 ? Int(a[5])! : 900
  let count = a.count > 6 ? Int(a[6])! : 24
  try? FileManager.default.createDirectory(atPath: a[2], withIntermediateDirectories: true)
  for i in 0..<count {
    let progress = CGFloat(i) / CGFloat(count - 1)
    let name = String(format: "%@/splash-drip-%02d.png", a[2], i)
    renderSplash(to: name, letter: a[3], dot: a[4], width: width, progress: progress)
  }
  print("frames → \(a[2]) (\(count) images)")
default:
  print("usage: icon <out> <bg> <letter> <dot> [size] | splash <out> <letter> <dot> [width] [progress] | frames <dir> <letter> <dot> [width] [count]")
  exit(1)
}
