import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

struct Vec3 {
    var r: Double
    var g: Double
    var b: Double

    static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(r: a.r + b.r, g: a.g + b.g, b: a.b + b.b) }
    static func * (a: Vec3, s: Double) -> Vec3 { Vec3(r: a.r * s, g: a.g * s, b: a.b * s) }
    static func * (a: Vec3, b: Vec3) -> Vec3 { Vec3(r: a.r * b.r, g: a.g * b.g, b: a.b * b.b) }
}

@inline(__always)
func clamp01(_ x: Double) -> Double { min(1.0, max(0.0, x)) }

@inline(__always)
func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * clamp01(t) }

@inline(__always)
func mix(_ a: Vec3, _ b: Vec3, _ t: Double) -> Vec3 {
    let k = clamp01(t)
    return Vec3(r: a.r + (b.r - a.r) * k, g: a.g + (b.g - a.g) * k, b: a.b + (b.b - a.b) * k)
}

@inline(__always)
func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
    let t = clamp01((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)
}

@inline(__always)
func hash21(_ x: Double, _ y: Double) -> Double {
    let px = (x * 123.34).truncatingRemainder(dividingBy: 1.0)
    let py = (y * 456.21).truncatingRemainder(dividingBy: 1.0)
    let ax = px < 0 ? px + 1.0 : px
    let ay = py < 0 ? py + 1.0 : py
    let d = ax * (ay + 45.32) + ay * (ax + 45.32)
    let v = (ax + d) * (ay + d)
    let f = v.truncatingRemainder(dividingBy: 1.0)
    return f < 0 ? f + 1.0 : f
}

func valueNoise(_ x: Double, _ y: Double) -> Double {
    let ix = floor(x), iy = floor(y)
    let fx = x - ix, fy = y - iy
    let ux = fx * fx * (3.0 - 2.0 * fx)
    let uy = fy * fy * (3.0 - 2.0 * fy)
    let a = hash21(ix, iy)
    let b = hash21(ix + 1, iy)
    let c = hash21(ix, iy + 1)
    let d = hash21(ix + 1, iy + 1)
    return (a + (b - a) * ux) + (c - a) * uy * (1.0 - ux) + (d - b) * ux * uy
}

func fbm(_ x: Double, _ y: Double) -> Double {
    var v = 0.0
    var amp = 0.5
    var px = x, py = y
    for _ in 0..<4 {
        v += amp * valueNoise(px, py)
        let nx = 0.8 * px - 0.6 * py
        let ny = 0.6 * px + 0.8 * py
        px = nx * 2.02
        py = ny * 2.02
        amp *= 0.5
    }
    return v
}

func dryBrushNoise(_ u: Double, _ v: Double) -> Double {
    let n1 = fbm(u * 2.4, v * 9.5)
    let n2 = fbm(u * 6.5 + 4.1, v * 26.0 - 1.7)
    let n3 = valueNoise(u * 14.0, v * 58.0)
    return (n1 * 0.55 + n2 * 0.30 + n3 * 0.15) - 0.5
}

func linenTexture(_ px: Double, _ py: Double) -> Double {
    let warp = sin(px * 1.45) * 0.5 + 0.5
    let weft = sin(py * 1.45) * 0.5 + 0.5
    let grain = valueNoise(px * 0.25, py * 0.25) - 0.5
    return ((warp * 0.5 + weft * 0.5) - 0.5) * 0.018 + grain * 0.022
}

@inline(__always)
func scumbledStep(_ edge: Double, _ y: Double, _ softness: Double, _ brushDisp: Double) -> Double {
    return smoothstep(edge - softness, edge + softness, y + brushDisp)
}

struct PaletteSpec {
    let id: String
    let topLight: Vec3
    let midWarm: Vec3
    let midDeep: Vec3
    let botBlue: Vec3
    let botMid: Vec3
    let nightObs: Vec3
    let nightMid: Vec3
    let nightGlow: Vec3
}

let palettes: [PaletteSpec] = [
    PaletteSpec(
        id: "venetian",
        topLight: Vec3(r: 0.937, g: 0.902, b: 0.835),
        midWarm:  Vec3(r: 0.788, g: 0.465, b: 0.225),
        midDeep:  Vec3(r: 0.588, g: 0.282, b: 0.138),
        botBlue:  Vec3(r: 0.075, g: 0.161, b: 0.259),
        botMid:   Vec3(r: 0.155, g: 0.278, b: 0.400),
        nightObs: Vec3(r: 0.045, g: 0.065, b: 0.096),
        nightMid: Vec3(r: 0.105, g: 0.155, b: 0.238),
        nightGlow:Vec3(r: 0.285, g: 0.175, b: 0.115)
    ),
    PaletteSpec(
        id: "celadon",
        topLight: Vec3(r: 0.935, g: 0.925, b: 0.895),
        midWarm:  Vec3(r: 0.435, g: 0.575, b: 0.555),
        midDeep:  Vec3(r: 0.285, g: 0.430, b: 0.428),
        botBlue:  Vec3(r: 0.085, g: 0.180, b: 0.200),
        botMid:   Vec3(r: 0.195, g: 0.335, b: 0.350),
        nightObs: Vec3(r: 0.040, g: 0.072, b: 0.082),
        nightMid: Vec3(r: 0.095, g: 0.182, b: 0.198),
        nightGlow:Vec3(r: 0.175, g: 0.285, b: 0.275)
    ),
    PaletteSpec(
        id: "burgundy",
        topLight: Vec3(r: 0.914, g: 0.875, b: 0.888),
        midWarm:  Vec3(r: 0.555, g: 0.165, b: 0.275),
        midDeep:  Vec3(r: 0.365, g: 0.082, b: 0.178),
        botBlue:  Vec3(r: 0.118, g: 0.062, b: 0.145),
        botMid:   Vec3(r: 0.228, g: 0.125, b: 0.268),
        nightObs: Vec3(r: 0.064, g: 0.036, b: 0.078),
        nightMid: Vec3(r: 0.155, g: 0.074, b: 0.185),
        nightGlow:Vec3(r: 0.340, g: 0.100, b: 0.182)
    ),
]

func renderOilCanvas(size: Int, palette: PaletteSpec, isNight: Bool, clipCircle: Bool) -> [UInt8] {
    var bytes = [UInt8](repeating: 0, count: size * size * 4)
    let center = Double(size) * 0.5
    let radius = center + 1.5

    for y in 0..<size {
        let v = (Double(y) + 0.5) / Double(size)
        for x in 0..<size {
            let idx = (y * size + x) * 4
            if clipCircle {
                let dx = Double(x) + 0.5 - center
                let dy = Double(y) + 0.5 - center
                if dx * dx + dy * dy > radius * radius {
                    bytes[idx] = 0; bytes[idx+1] = 0; bytes[idx+2] = 0; bytes[idx+3] = 255
                    continue
                }
            }
            let u = (Double(x) + 0.5) / Double(size)
            let brush = dryBrushNoise(u, v)
            let fineBrush = fbm(u * 7.0, v * 32.0) - 0.5
            let linen = linenTexture(Double(x), Double(y))

            var rgb: Vec3
            if !isNight {
                // Daylight WatchFace composition:
                // 0.00..0.41 open linen sky for time, 0.41..0.72 rich oil band for dual curve, 0.72..1.00 velvety dark base for BB/HR/STR
                let topWash = fbm(u * 3.0, v * 5.0)
                let upper = mix(palette.topLight, palette.topLight * Vec3(r: 0.955, g: 0.938, b: 0.895), topWash * 0.65)
                let midColor = mix(palette.midWarm, palette.midDeep, clamp01(0.32 + fineBrush * 0.75 + (v - 0.40) * 0.7))
                let tMid = scumbledStep(0.41, v, 0.075, brush * 0.085)
                let tBlue = scumbledStep(0.71, v, 0.085, brush * 0.095 - fineBrush * 0.03)
                let lower = mix(palette.botMid, palette.botBlue, smoothstep(0.68, 0.96, v) + fineBrush * 0.16)
                rgb = mix(mix(upper, midColor, tMid), lower, tBlue)
                rgb = Vec3(r: clamp01(rgb.r + linen), g: clamp01(rgb.g + linen), b: clamp01(rgb.b + linen))
            } else {
                // Night Nocturne: smoked obsidian upper -> velvety mid-band horizon glow -> obsidian lower
                let eBand = exp(-pow((v - 0.58 + brush * 0.05) / 0.15, 2.0))
                let nField = mix(palette.nightMid, palette.nightGlow, eBand * 0.52)
                let nWithBrush = Vec3(r: nField.r + fineBrush * 0.025, g: nField.g + fineBrush * 0.025, b: nField.b + fineBrush * 0.025)
                let tMid = scumbledStep(0.39, v, 0.12, brush * 0.11)
                let tBot = scumbledStep(0.78, v, 0.11, brush * 0.09)
                rgb = mix(palette.nightObs, nWithBrush, tMid)
                rgb = mix(rgb, palette.nightObs * 0.85, tBot)
                let l = linen * 0.55
                rgb = Vec3(r: clamp01(rgb.r + l), g: clamp01(rgb.g + l), b: clamp01(rgb.b + l))
            }

            bytes[idx]     = UInt8(clamp01(rgb.r) * 255.0 + 0.5)
            bytes[idx + 1] = UInt8(clamp01(rgb.g) * 255.0 + 0.5)
            bytes[idx + 2] = UInt8(clamp01(rgb.b) * 255.0 + 0.5)
            bytes[idx + 3] = 255
        }
    }
    return bytes
}

func savePNG(bytes: [UInt8], size: Int, path: String, overlayCurve: Bool = false) {
    let cs = CGColorSpaceCreateDeviceRGB()
    var mutable = bytes
    guard let ctx = CGContext(
        data: &mutable,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { fatalError("CGContext failed") }

    if overlayCurve {
        // Draw iconic Noontide etched curve & hollow node for the 65x65 launcher icon
        let s = CGFloat(size)
        ctx.setStrokeColor(CGColor(red: 0.98, green: 0.965, blue: 0.933, alpha: 0.95))
        ctx.setLineWidth(max(1.8, s * 0.04))
        ctx.setLineCap(.round)
        ctx.beginPath()
        for i in 0...32 {
            let t = Double(i) / 32.0
            let x = s * CGFloat(0.10 + 0.80 * t)
            let yNorm = 0.52 + 0.22 * sin(t * .pi * 1.45 - 0.35) - 0.10 * exp(-pow((t - 0.62) / 0.16, 2.0))
            let y = s * CGFloat(yNorm)
            if i == 0 { ctx.move(to: CGPoint(x: x, y: y)) }
            else { ctx.addLine(to: CGPoint(x: x, y: y)) }
        }
        ctx.strokePath()
        let nx = s * 0.44
        let ny = s * 0.69
        let nr = s * 0.085
        ctx.setFillColor(CGColor(red: 0.788, green: 0.465, blue: 0.225, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: nx - nr, y: ny - nr, width: nr * 2, height: nr * 2))
        ctx.setStrokeColor(CGColor(red: 0.98, green: 0.965, blue: 0.933, alpha: 1.0))
        ctx.setLineWidth(max(1.5, s * 0.035))
        ctx.strokeEllipse(in: CGRect(x: nx - nr, y: ny - nr, width: nr * 2, height: nr * 2))
    }

    guard let cgImg = ctx.makeImage() else { fatalError("makeImage failed") }
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("CGImageDestination failed")
    }
    CGImageDestinationAddImage(dest, cgImg, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("Finalize PNG failed") }
}

let rootDir = "/Users/baoxubing/Documents/noontide-garmin"
let sizes = [454, 416, 390, 360]

for sz in sizes {
    let dir = "\(rootDir)/resources-round-\(sz)x\(sz)/drawables"
    for p in palettes {
        let dayBytes = renderOilCanvas(size: sz, palette: p, isNight: false, clipCircle: true)
        savePNG(bytes: dayBytes, size: sz, path: "\(dir)/bg_\(p.id)_day.png")

        let nightBytes = renderOilCanvas(size: sz, palette: p, isNight: true, clipCircle: true)
        savePNG(bytes: nightBytes, size: sz, path: "\(dir)/bg_\(p.id)_night.png")
    }
    let xml = """
    <drawables xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="https://developer.garmin.com/downloads/connect-iq/resources.xsd">
        <bitmap id="BgVenetianDay" filename="bg_venetian_day.png" packingFormat="png" dithering="floyd_steinberg" />
        <bitmap id="BgVenetianNight" filename="bg_venetian_night.png" packingFormat="png" dithering="floyd_steinberg" />
        <bitmap id="BgCeladonDay" filename="bg_celadon_day.png" packingFormat="png" dithering="floyd_steinberg" />
        <bitmap id="BgCeladonNight" filename="bg_celadon_night.png" packingFormat="png" dithering="floyd_steinberg" />
        <bitmap id="BgBurgundyDay" filename="bg_burgundy_day.png" packingFormat="png" dithering="floyd_steinberg" />
        <bitmap id="BgBurgundyNight" filename="bg_burgundy_night.png" packingFormat="png" dithering="floyd_steinberg" />
    </drawables>
    """
    try! xml.write(toFile: "\(dir)/drawables.xml", atomically: true, encoding: .utf8)
    print("Generated round-\(sz)x\(sz) (6 oil canvases + drawables.xml)")
}

let iconBytes = renderOilCanvas(size: 65, palette: palettes[0], isNight: false, clipCircle: true)
savePNG(bytes: iconBytes, size: 65, path: "\(rootDir)/resources/drawables/launcher_icon.png", overlayCurve: true)
print("Generated launcher_icon.png")
