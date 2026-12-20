import Foundation
import AppKit
import CoreGraphics

// Renders the 4-panel README preview (docs/preview-themes.png) matching NoontideView.mc pixel geometry.

let rootDir = "/Users/baoxubing/Documents/noontide-garmin"
let bgDir = "\(rootDir)/resources-round-454x454/drawables"
let outPath = "\(rootDir)/docs/preview-themes.png"

struct ColorHex {
    static func ns(_ hex: UInt32, alpha: CGFloat = 1.0) -> NSColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return NSColor(calibratedRed: r, green: g, blue: b, alpha: alpha)
    }
}

let INK_DARK       : UInt32 = 0x1C1F26
let INK_DARK_MUTED : UInt32 = 0x525660
let INK_IVORY      : UInt32 = 0xFAF6EE
let INK_IVORY_MUTE : UInt32 = 0xC4BFB6
let INK_AOD        : UInt32 = 0xC8C2B8
let INK_AOD_DIM    : UInt32 = 0x9A948A
let GOLD_CAFF_BB   : UInt32 = 0xFFDF80
let WARN_DAY_DOT   : UInt32 = 0xC86B35
let NODE_VENETIAN  : UInt32 = 0xC97739
let NODE_CELADON   : UInt32 = 0x5A8C86
let NODE_BURGUNDY  : UInt32 = 0x9C3050

enum WeatherIcon { case sun, cloud, moon }

struct WatchSpec {
    let caption: String
    let bgFile: String?      // nil for AOD
    let isNight: Bool
    let isAod: Bool
    let nodeHex: UInt32
    let dateStr: String
    let weatherIcon: WeatherIcon
    let tempStr: String
    let timeStr: String
    let nowHour: Double
    let phaseStr: String
    let strained: Bool
    let bb: Int
    let hr: Int
    let str: Int
    let cal: Int
    let stepsStr: String
    let distStr: String
    let batStr: String
    let bbSeries: [(Double, Double)]
}

func buildCircadianCurve(wakeHour: Double, nowHour: Double, bb: Int, stress: Int) -> [Double] {
    var scale = 1.0
    if bb < 55 {
        scale -= Double(55 - bb) * 0.0055
    } else if bb > 75 {
        scale += Double(bb - 75) * 0.0025
    }
    if stress > 50 {
        scale -= Double(stress - 50) * 0.0025
    }
    scale = max(0.66, min(1.06, scale))

    var out: [Double] = []
    for i in 0...40 {
        let h = 6.0 + Double(i) * 0.5
        let hSinceWake = max(0.0, h - wakeHour)
        let sProc = 1.0 - 0.62 * (1.0 - exp(-hSinceWake / 15.5))
        let cMain = 0.5 + 0.5 * cos((h - 15.2) * .pi / 12.0)
        let dip = 0.14 * exp(-pow((h - 14.3) / 1.9, 2.0))
        let eveningBump = 0.11 * exp(-pow((h - 19.0) / 1.8, 2.0))
        let inertia = 0.30 * exp(-hSinceWake / 1.35)
        let raw = (0.46 * sProc + 0.54 * cMain - dip + eveningBump - inertia) * scale
        let clamped = max(0.12, min(0.94, raw))
        out.append(clamped)
    }
    return out
}

func normalizeEnergy(_ e: Double) -> Double {
    return max(0.0, min(1.0, (e - 0.11) / 0.84))
}

func sampleCurve(_ curve: [Double], at hour: Double) -> Double {
    let idxF = (hour - 6.0) * 2.0
    if idxF <= 0 { return curve[0] }
    if idxF >= 40 { return curve[40] }
    let lo = Int(idxF)
    let hi = min(40, lo + 1)
    let frac = idxF - Double(lo)
    return curve[lo] + (curve[hi] - curve[lo]) * frac
}

func drawCenteredText(_ text: String, x: CGFloat, y: CGFloat, font: NSFont, color: NSColor) {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color
    ]
    let str = NSAttributedString(string: text, attributes: attrs)
    let sz = str.size()
    str.draw(at: NSPoint(x: x - sz.width / 2.0, y: y))
}

func drawLeftText(_ text: String, x: CGFloat, y: CGFloat, font: NSFont, color: NSColor) -> CGFloat {
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color
    ]
    let str = NSAttributedString(string: text, attributes: attrs)
    str.draw(at: NSPoint(x: x, y: y))
    return str.size().width
}

func drawWeatherGlyph(ctx: CGContext, cx: CGFloat, cy: CGFloat, icon: WeatherIcon, color: NSColor) {
    ctx.saveGState()
    ctx.setStrokeColor(color.cgColor)
    ctx.setFillColor(color.cgColor)
    ctx.setLineCap(.round)
    ctx.setLineWidth(1.3)
    switch icon {
    case .sun:
        ctx.strokeEllipse(in: CGRect(x: cx - 3.2, y: cy - 3.2, width: 6.4, height: 6.4))
        let rays: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0, -6.5, 0, -5.0), (0, 5.0, 0, 6.5),
            (-6.5, 0, -5.0, 0), (5.0, 0, 6.5, 0)
        ]
        for (x1, y1, x2, y2) in rays {
            ctx.move(to: CGPoint(x: cx + x1, y: cy + y1))
            ctx.addLine(to: CGPoint(x: cx + x2, y: cy + y2))
        }
        ctx.strokePath()
    case .cloud:
        ctx.strokeEllipse(in: CGRect(x: cx - 5.2, y: cy - 4.2, width: 6.2, height: 6.2))
        ctx.strokeEllipse(in: CGRect(x: cx - 0.5, y: cy - 2.2, width: 4.6, height: 4.6))
        ctx.move(to: CGPoint(x: cx - 5.5, y: cy + 2.4))
        ctx.addLine(to: CGPoint(x: cx + 5.2, y: cy + 2.4))
        ctx.strokePath()
    case .moon:
        ctx.setLineWidth(1.8)
        ctx.addArc(center: CGPoint(x: cx, y: cy), radius: 4.5, startAngle: 0.65, endAngle: 4.4, clockwise: false)
        ctx.strokePath()
    }
    ctx.restoreGState()
}

func drawMoonZzz(ctx: CGContext, x: CGFloat, y: CGFloat, color: NSColor) {
    ctx.saveGState()
    ctx.setStrokeColor(color.cgColor)
    ctx.setLineCap(.round)
    ctx.setLineWidth(1.2)
    ctx.strokeEllipse(in: CGRect(x: x - 3, y: y - 3, width: 6, height: 6))

    // Crescent
    ctx.setLineWidth(1.9)
    ctx.addArc(center: CGPoint(x: x - 4, y: y - 16), radius: 5, startAngle: 0.55, endAngle: 4.3, clockwise: false)
    ctx.strokePath()

    // Two tiny z glyphs
    ctx.setLineWidth(1.1)
    let zx = x + 3, zy = y - 21
    ctx.move(to: CGPoint(x: zx, y: zy))
    ctx.addLine(to: CGPoint(x: zx + 4, y: zy))
    ctx.addLine(to: CGPoint(x: zx, y: zy + 4))
    ctx.addLine(to: CGPoint(x: zx + 4, y: zy + 4))
    let z2x = x + 8, z2y = y - 25
    ctx.move(to: CGPoint(x: z2x, y: z2y))
    ctx.addLine(to: CGPoint(x: z2x + 3, y: z2y))
    ctx.addLine(to: CGPoint(x: z2x, y: z2y + 3))
    ctx.addLine(to: CGPoint(x: z2x + 3, y: z2y + 3))
    ctx.strokePath()
    ctx.restoreGState()
}

func drawWatchDial(ctx: CGContext, origin: CGPoint, spec: WatchSpec) {
    let dialSize: CGFloat = 454
    let r = dialSize / 2.0

    // Outer bezel ring
    ctx.saveGState()
    ctx.setFillColor(ColorHex.ns(0x282C33).cgColor)
    ctx.fillEllipse(in: CGRect(x: origin.x - 14, y: origin.y - 14, width: dialSize + 28, height: dialSize + 28))
    ctx.setStrokeColor(ColorHex.ns(0x3B404A).cgColor)
    ctx.setLineWidth(1.5)
    ctx.strokeEllipse(in: CGRect(x: origin.x - 14, y: origin.y - 14, width: dialSize + 28, height: dialSize + 28))
    ctx.setFillColor(NSColor.black.cgColor)
    ctx.fillEllipse(in: CGRect(x: origin.x - 4, y: origin.y - 4, width: dialSize + 8, height: dialSize + 8))

    // Clip to 454x454 circular screen
    ctx.addEllipse(in: CGRect(x: origin.x, y: origin.y, width: dialSize, height: dialSize))
    ctx.clip()

    // Translate into dial-local flipped coords (origin top-left of dial)
    ctx.translateBy(x: origin.x, y: origin.y)

    if spec.isAod {
        ctx.setFillColor(NSColor.black.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: dialSize, height: dialSize))
    } else if let bgName = spec.bgFile, let img = NSImage(contentsOfFile: "\(bgDir)/\(bgName)") {
        // Draw flipped properly
        NSGraphicsContext.saveGraphicsState()
        let rect = CGRect(x: 0, y: 0, width: dialSize, height: dialSize)
        img.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
    }

    let fHero    = NSFont.systemFont(ofSize: 94, weight: .light)
    let fAod     = NSFont.systemFont(ofSize: 84, weight: .light)
    let fMetric  = NSFont.systemFont(ofSize: 30, weight: .regular)
    let fCaption = NSFont.systemFont(ofSize: 19, weight: .regular)
    let fMicro   = NSFont.systemFont(ofSize: 15.5, weight: .regular)

    let curve = buildCircadianCurve(wakeHour: 6.75, nowHour: spec.nowHour, bb: spec.bb, stress: spec.str)

    if spec.isAod {
        // AOD Time
        drawCenteredText(spec.timeStr, x: r, y: dialSize * 0.21, font: fAod, color: ColorHex.ns(INK_AOD))

        // AOD 2px etched curve
        let left = dialSize * 0.16, right = dialSize * 0.84
        let top = dialSize * 0.50, bottom = dialSize * 0.67
        let plotW = right - left, plotH = bottom - top

        ctx.setStrokeColor(ColorHex.ns(INK_AOD_DIM).cgColor)
        ctx.setLineWidth(2.0)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.beginPath()
        for j in 0...40 {
            let t = CGFloat(j) / 40.0
            let e = CGFloat(normalizeEnergy(curve[j]))
            let pt = CGPoint(x: left + t * plotW, y: top + (1.0 - e) * plotH)
            if j == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
        }
        ctx.strokePath()

        let nowT = CGFloat((spec.nowHour - 6.0) / 20.0)
        let nowX = left + nowT * plotW
        let nowY = top + (1.0 - CGFloat(normalizeEnergy(sampleCurve(curve, at: spec.nowHour)))) * plotH
        ctx.setFillColor(ColorHex.ns(INK_AOD).cgColor)
        ctx.fillEllipse(in: CGRect(x: nowX - 4, y: nowY - 4, width: 8, height: 8))

        drawCenteredText("BB \(spec.bb)", x: r, y: dialSize * 0.745, font: fCaption, color: ColorHex.ns(INK_AOD_DIM))
        ctx.restoreGState()
        return
    }

    let upperInk   = ColorHex.ns(spec.isNight ? INK_IVORY : INK_DARK)
    let upperMuted = ColorHex.ns(spec.isNight ? INK_IVORY_MUTE : INK_DARK_MUTED)
    let ivory      = ColorHex.ns(INK_IVORY)
    let ivoryMute  = ColorHex.ns(INK_IVORY_MUTE)
    let gold       = ColorHex.ns(GOLD_CAFF_BB)

    // 1. Top editorial header: Date · Weather glyph Temp
    let topY = dialSize * 0.068
    let sep = " · "
    let dateAttrs: [NSAttributedString.Key: Any] = [.font: fCaption, .foregroundColor: upperMuted]
    let dateW = NSAttributedString(string: spec.dateStr + sep, attributes: dateAttrs).size().width
    let tempW = NSAttributedString(string: spec.tempStr, attributes: dateAttrs).size().width
    let iconW: CGFloat = 18
    let totalHeaderW = dateW + iconW + 4 + tempW
    let startX = r - totalHeaderW / 2.0
    _ = drawLeftText(spec.dateStr + sep, x: startX, y: topY, font: fCaption, color: upperMuted)
    let capH = NSAttributedString(string: "0", attributes: dateAttrs).size().height
    drawWeatherGlyph(ctx: ctx, cx: startX + dateW + iconW / 2.0, cy: topY + capH / 2.0, icon: spec.weatherIcon, color: upperMuted)
    _ = drawLeftText(spec.tempStr, x: startX + dateW + iconW + 4, y: topY, font: fCaption, color: upperMuted)

    // 2. Hero Time
    drawCenteredText(spec.timeStr, x: r, y: dialSize * 0.122, font: fHero, color: upperInk)

    // 3. Circadian Phase + Energy %
    let phaseY = dialSize * 0.348
    drawCenteredText(spec.phaseStr, x: r, y: phaseY, font: fCaption, color: upperMuted)
    if spec.strained {
        let tw = NSAttributedString(string: spec.phaseStr, attributes: dateAttrs).size().width
        ctx.setFillColor(ColorHex.ns(spec.isNight ? GOLD_CAFF_BB : WARN_DAY_DOT).cgColor)
        ctx.fillEllipse(in: CGRect(x: r - tw / 2.0 - 14, y: phaseY + capH / 2.0 - 3.5, width: 7, height: 7))
    }

    // 4. Dual Etched Curve
    let plotLeft = dialSize * 0.125
    let plotRight = dialSize * 0.875
    let plotTop = dialSize * 0.424
    let plotBottom = dialSize * 0.635
    let plotW = plotRight - plotLeft
    let plotH = plotBottom - plotTop

    // 4A. Dashed gold Garmin Body Battery trace
    if spec.bbSeries.count >= 2 {
        ctx.saveGState()
        ctx.setStrokeColor(gold.cgColor)
        ctx.setLineWidth(2.0)
        ctx.setLineDash(phase: 0, lengths: [5, 4])
        ctx.beginPath()
        for (idx, pt) in spec.bbSeries.enumerated() {
            let px = plotLeft + CGFloat((pt.0 - 6.0) / 20.0) * plotW
            let py = plotTop + CGFloat(1.0 - pt.1 / 100.0) * plotH
            if idx == 0 { ctx.move(to: CGPoint(x: px, y: py)) }
            else { ctx.addLine(to: CGPoint(x: px, y: py)) }
        }
        ctx.strokePath()
        if let last = spec.bbSeries.last {
            let lx = plotLeft + CGFloat((last.0 - 6.0) / 20.0) * plotW
            let ly = plotTop + CGFloat(1.0 - last.1 / 100.0) * plotH
            ctx.setFillColor(gold.cgColor)
            ctx.fillEllipse(in: CGRect(x: lx - 3, y: ly - 3, width: 6, height: 6))
        }
        ctx.restoreGState()
    }

    // 4B. Solid ivory 24h Circadian curve
    ctx.saveGState()
    ctx.setStrokeColor(ivory.cgColor)
    ctx.setLineWidth(2.2)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.beginPath()
    for j in 0...40 {
        let t = CGFloat(j) / 40.0
        let e = CGFloat(normalizeEnergy(curve[j]))
        let pt = CGPoint(x: plotLeft + t * plotW, y: plotTop + (1.0 - e) * plotH)
        if j == 0 { ctx.move(to: pt) } else { ctx.addLine(to: pt) }
    }
    ctx.strokePath()
    ctx.restoreGState()

    // 4C. Bedtime moon.zzz marker at 23:00
    let bedHour = 23.0
    let bedX = plotLeft + CGFloat((bedHour - 6.0) / 20.0) * plotW
    let bedY = plotTop + CGFloat(1.0 - normalizeEnergy(sampleCurve(curve, at: bedHour))) * plotH
    let nowX = plotLeft + CGFloat((spec.nowHour - 6.0) / 20.0) * plotW
    let nowY = plotTop + CGFloat(1.0 - normalizeEnergy(sampleCurve(curve, at: spec.nowHour))) * plotH
    if abs(bedX - nowX) > 26 {
        drawMoonZzz(ctx: ctx, x: bedX, y: bedY, color: ivory)
    }

    // Vertical dotted thread
    ctx.saveGState()
    ctx.setStrokeColor(ivoryMute.withAlphaComponent(0.75).cgColor)
    ctx.setLineWidth(1.0)
    ctx.setLineDash(phase: 0, lengths: [2, 4])
    ctx.move(to: CGPoint(x: nowX, y: nowY + 7))
    ctx.addLine(to: CGPoint(x: nowX, y: plotBottom))
    ctx.strokePath()
    ctx.restoreGState()

    // Current node
    if spec.isNight {
        ctx.setFillColor(ivory.cgColor)
        ctx.fillEllipse(in: CGRect(x: nowX - 5, y: nowY - 5, width: 10, height: 10))
    } else {
        ctx.setFillColor(ColorHex.ns(spec.nodeHex).cgColor)
        ctx.fillEllipse(in: CGRect(x: nowX - 5, y: nowY - 5, width: 10, height: 10))
        ctx.setStrokeColor(ivory.cgColor)
        ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: CGRect(x: nowX - 5, y: nowY - 5, width: 10, height: 10))
    }

    // Time ruler
    let rulerY = plotBottom + 8
    let rulerHours = [6, 10, 14, 18, 22, 26]
    let rulerLabels = ["06", "10", "14", "18", "22", "02"]
    for i in 0..<6 {
        let rx = plotLeft + CGFloat(Double(rulerHours[i] - 6) / 20.0) * plotW
        drawCenteredText(rulerLabels[i], x: rx, y: rulerY, font: fMicro, color: ivoryMute)
    }

    // 5. 4-Column Telemetry Quartet: BB | HR | STR | CAL
    let metricsY = dialSize * 0.714
    let valOffset = dialSize * 0.048
    let colStep = dialSize * 0.176
    let halfStep = colStep / 2.0
    let cols: [(CGFloat, String, String, NSColor)] = [
        (r - colStep - halfStep, "BB",  "\(spec.bb)",  gold),
        (r - halfStep,           "HR",  "\(spec.hr)",  ivory),
        (r + halfStep,           "STR", "\(spec.str)", ivory),
        (r + colStep + halfStep, "CAL", "\(spec.cal)", ivory),
    ]
    for (x, label, val, color) in cols {
        drawCenteredText(label, x: x, y: metricsY, font: fMicro, color: ivoryMute)
        drawCenteredText(val,   x: x, y: metricsY + valOffset, font: fMetric, color: color)
    }

    // 3 Hairlines
    ctx.setStrokeColor(ivoryMute.withAlphaComponent(0.55).cgColor)
    ctx.setLineWidth(1.0)
    let lineTop = metricsY + dialSize * 0.013
    let lineBot = metricsY + dialSize * 0.110
    for lx in [r - colStep, r, r + colStep] {
        ctx.move(to: CGPoint(x: lx, y: lineTop))
        ctx.addLine(to: CGPoint(x: lx, y: lineBot))
    }
    ctx.strokePath()

    // 6. Quiet Bottom Arc Footer: Steps · Distance · Watch Battery
    let footStr = "\(spec.stepsStr) · \(spec.distStr) · \(spec.batStr)"
    drawCenteredText(footStr, x: r, y: dialSize * 0.858, font: fMicro, color: ivoryMute)

    ctx.restoreGState()
}

let specs: [WatchSpec] = [
    WatchSpec(
        caption: "Venetian · Day (Dual Curve)",
        bgFile: "bg_venetian_day.png",
        isNight: false, isAod: false,
        nodeHex: NODE_VENETIAN,
        dateStr: "DEC 20 · SUN", weatherIcon: .sun, tempStr: "14°",
        timeStr: "08:05", nowHour: 8.08,
        phaseStr: "MORNING RISE · 68%", strained: false,
        bb: 74, hr: 62, str: 22, cal: 640,
        stepsStr: "4,280 STP", distStr: "3.1 KM", batStr: "92%",
        bbSeries: [(6.5, 80), (7.2, 77), (8.08, 74)]
    ),
    WatchSpec(
        caption: "Celadon · Day (Low BB 47)",
        bgFile: "bg_celadon_day.png",
        isNight: false, isAod: false,
        nodeHex: NODE_CELADON,
        dateStr: "DEC 20 · SUN", weatherIcon: .cloud, tempStr: "12°",
        timeStr: "14:20", nowHour: 14.33,
        phaseStr: "AFTERNOON DIP · 51%", strained: true,
        bb: 47, hr: 71, str: 58, cal: 1420,
        stepsStr: "7,840 STP", distStr: "5.8 KM", batStr: "84%",
        bbSeries: [(6.5, 74), (8.5, 65), (10.5, 58), (12.5, 52), (14.33, 47)]
    ),
    WatchSpec(
        caption: "Burgundy · Nocturne",
        bgFile: "bg_burgundy_night.png",
        isNight: true, isAod: false,
        nodeHex: NODE_BURGUNDY,
        dateStr: "DEC 20 · SUN", weatherIcon: .moon, tempStr: "9°",
        timeStr: "21:15", nowHour: 21.25,
        phaseStr: "WIND DOWN · 38%", strained: true,
        bb: 24, hr: 56, str: 18, cal: 2180,
        stepsStr: "10,420 STP", distStr: "7.9 KM", batStr: "76%",
        bbSeries: [(6.5, 76), (9.0, 62), (12.0, 52), (15.0, 42), (18.0, 32), (21.25, 24)]
    ),
    WatchSpec(
        caption: "AMOLED AOD (<6% lit · 2px curve)",
        bgFile: nil,
        isNight: true, isAod: true,
        nodeHex: NODE_VENETIAN,
        dateStr: "", weatherIcon: .moon, tempStr: "",
        timeStr: "08:05", nowHour: 8.08,
        phaseStr: "", strained: false,
        bb: 74, hr: 62, str: 22, cal: 640,
        stepsStr: "", distStr: "", batStr: "",
        bbSeries: []
    )
]

let canvasW = 1140
let canvasH = 1220

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: canvasW,
    pixelsHigh: canvasH,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .calibratedRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else { fatalError("Bitmap creation failed") }

NSGraphicsContext.saveGraphicsState()
let baseCtx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
// Flip coordinate system so (0, 0) is top-left AND inform NSGraphicsContext it is flipped
baseCtx.translateBy(x: 0, y: CGFloat(canvasH))
baseCtx.scaleBy(x: 1, y: -1)
let gCtx = NSGraphicsContext(cgContext: baseCtx, flipped: true)
NSGraphicsContext.current = gCtx
let ctx = gCtx.cgContext

// Dark gallery backdrop
ctx.setFillColor(ColorHex.ns(0x13161B).cgColor)
ctx.fill(CGRect(x: 0, y: 0, width: canvasW, height: canvasH))

// Top header title
let titleFont = NSFont.systemFont(ofSize: 18, weight: .medium)
drawCenteredText(
    "NOONTIDE · GARMIN AMOLED WATCH FACE",
    x: CGFloat(canvasW) / 2.0,
    y: 28,
    font: titleFont,
    color: ColorHex.ns(0x9BA2AE)
)

let origins: [CGPoint] = [
    CGPoint(x: 68,  y: 96),
    CGPoint(x: 618, y: 96),
    CGPoint(x: 68,  y: 660),
    CGPoint(x: 618, y: 660)
]

let capFont = NSFont.systemFont(ofSize: 16, weight: .regular)
for (idx, spec) in specs.enumerated() {
    let orig = origins[idx]
    drawWatchDial(ctx: ctx, origin: orig, spec: spec)
    drawCenteredText(
        spec.caption,
        x: orig.x + 227,
        y: orig.y + 482,
        font: capFont,
        color: ColorHex.ns(0xA6ACB8)
    )
}

NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fatalError("PNG encoding failed")
}
try! pngData.write(to: URL(fileURLWithPath: outPath))
print("Rendered updated preview to \(outPath) (\(pngData.count) bytes)")
