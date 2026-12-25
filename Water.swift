// 河水：照片里的河床在水下晃，反光、碎冰顺流往下走。每个水面像素事先量好“沿河多远、离中线多远、离岸多远”（素材/river.py）
import AppKit
import Metal
import QuartzCore

let waterShader = """
#include <metal_stdlib>
using namespace metal;
struct W { float t, scale, ice, pad; float4 boat; float4 stones[10]; };
struct O { float4 pos [[position]]; float2 p; };
vertex O wv(uint v [[vertex_id]], uint i [[instance_id]], constant float2 *tiles [[buffer(0)]], constant float4 &view [[buffer(1)]]) {
  O o; o.p = tiles[i] + float2(v & 1, v >> 1) * 24; float2 n = (o.p - view.xy) / view.zw; o.pos = float4(n.x * 2 - 1, 1 - n.y * 2, 0, 1); return o;
}
static float hash(float3 p) { p = fract(p * float3(.1031, .1030, .0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
static float2 hash2(float n) { return fract(sin(float2(n * 12.9898, n * 78.233)) * 43758.5453); }
// 噪声和它的坡度
static float3 noise(float2 x, float z) {
  float3 q = float3(x, z), i = floor(q), f = q - i, u = f * f * (3 - 2 * f), d = 6 * f * (1 - f);
  float a = hash(i), b = hash(i + float3(1, 0, 0)), c = hash(i + float3(0, 1, 0)), e = hash(i + float3(1, 1, 0));
  float a1 = hash(i + float3(0, 0, 1)), b1 = hash(i + float3(1, 0, 1)), c1 = hash(i + float3(0, 1, 1)), e1 = hash(i + float3(1, 1, 1));
  a = mix(a, a1, u.z); b = mix(b, b1, u.z); c = mix(c, c1, u.z); e = mix(e, e1, u.z);
  return float3(mix(mix(a, b, u.x), mix(c, e, u.x), u.y) - .5, mix(b - a, e - c, u.y) * d.x, mix(c - a, e - b, u.x) * d.y);
}
static float4 look(texture2d<float> map, float2 p) {
  float2 g = p / 2 - .25, i = floor(g), f = g - i; int2 n = int2(i), m = int2(755, 490);
  float4 a = map.read(uint2(clamp(n, int2(0), m))), b = map.read(uint2(clamp(n + int2(1, 0), int2(0), m)));
  float4 c = map.read(uint2(clamp(n + int2(0, 1), int2(0), m))), d = map.read(uint2(clamp(n + int2(1, 1), int2(0), m)));
  if (abs(a.x - b.x) + abs(a.x - c.x) + abs(a.x - d.x) > 60) return a;   // 溪流汇入处，两条河的刻度不混
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
fragment float4 wf(O in [[stage_in]], constant W &u [[buffer(0)]], texture2d<float> clean [[texture(0)]], texture2d<float> map [[texture(1)]], texture2d<float> mask [[texture(2)]]) {
  constexpr sampler s(filter::linear, address::clamp_to_edge);
  const float2 full = float2(1512, 982);
  float2 p = in.p; float m = mask.sample(s, p / full).r;
  if (m < .004) discard_fragment();
  float4 k = look(map, p); float big = step(.5, k.w), bank = k.z, t = u.t;
  float2 fs = float2(look(map, p + float2(1, 0)).x - k.x, look(map, p + float2(0, 1)).x - k.x);
  fs = length(fs) > 3 || length(fs) < .01 ? float2(-.7, .7) : normalize(fs); float2 fl = float2(-fs.y, fs.x);

  // 三层波纹，越细的走得越快；溪流窄，纹路跟着变小
  float z = mix(.55, 1.0, big), v = mix(13.0, 17.0, big); float2 q = float2(k.x, k.y) / z; float vt = v * t / z;
  float3 a = noise(float2((q.x - vt * .80) / 34, q.y / 10), t * .16), b = noise(float2((q.x - vt) / 13, q.y / 4.6 + 7), t * .30), c3 = noise(float2((q.x - vt * 1.2) / 5.2, q.y / 2.3 + 3), t * .55);
  float calm = smoothstep(0.0, mix(4.0, 12.0, big), bank);
  float h = a.x * .55 + b.x * .30 + c3.x * .15;
  float2 g = float2(a.y / 34 * 6 + b.y / 13 * 3.2 + c3.y / 5.2 * 1.1, a.z / 10 * 3.2 + b.z / 4.6 * 1.6 + c3.z / 2.3 * .55) * mix(.45, 1.0, calm);

  // 船在水里晃出来的一圈圈，和正在做的那块石头边上的水圈
  float rings = 0; float2 push = 0;
  float2 d = p - u.boat.xy, ax = float2(cos(-.663), sin(-.663)); float along = clamp(dot(d, ax), -24.0, 24.0); float2 near = d - ax * along; float r = length(near) - 6;
  if (r < 34 && big > .5) { float w = sin(r * .62 - t * 1.9) * exp(-max(r, 0.0) / 13) * smoothstep(-2.0, 3.0, r); push += near / max(length(near), .1) * w * .55; rings += max(w, 0.0) * .10; }
  for (int i = 0; i < 10; i++) if (u.stones[i].z > .01) {
    float2 e = p - u.stones[i].xy; float l = length(e), f = fract(t / 3.4), o = 0;
    for (int j = 0; j < 2; j++) { float g1 = fract(f + j * .5), R = 12 + g1 * 40; o += exp(-pow((l - R) / 2.0, 2)) * (1 - g1) * smoothstep(0.0, .12, g1); }
    push += e / max(l, .1) * o * .8 * u.stones[i].z; rings += o * .85 * u.stones[i].z;
  }
  float2 slope = fs * g.x + fl * g.y + push;

  float3 c = clean.sample(s, (p + slope * mix(2.2, 5.0, big) * min(1.0, bank / 6)) / full).rgb;
  float3 sky = float3(.60, .72, .88);
  c *= 1 + h * .55;
  c = mix(c, sky, saturate(.03 + h * .55) * calm * mix(.55, .75, big));
  float sun = dot(slope, float2(-.18, .98));
  // 水皮上的细亮纹：顺着流向拉长，成片地亮起又暗下去
  float2 wq = float2(q.x - vt * 1.05, q.y) + float2(c3.x, a.x) * 3.4;
  float3 r1 = noise(float2(wq.x / 15, wq.y / 3.1 + 20), t * .42), r2 = noise(float2(wq.x / 7.5 + 9, wq.y / 1.9), t * .6);
  float ridge = pow(saturate(1 - abs(r1.x) * 2.7), 5) + .6 * pow(saturate(1 - abs(r2.x) * 3.0), 6);
  float patch = smoothstep(-.12, .26, a.x + b.x * .35);
  c += ridge * (.03 + .27 * patch) * calm * mix(.75, 1.0, big) * float3(.86, .93, 1);
  float glint = smoothstep(.62, 1.35, sun) * (.35 + .65 * smoothstep(-.1, .25, a.x));
  c += glint * float3(1, .98, .94) * mix(.42, .50, big) * calm + rings * float3(.80, .90, 1);

  // 顺流漂下的薄冰：有棱角的小片，大的少，碎的多
  for (int lay = 0; lay < 2; lay++) {
    float cell = (lay ? 21.0 : 86.0) * mix(.62, 1.0, big), run = k.x - v * (lay ? .97 : .90) * t, id0 = floor(run / cell), gather = smoothstep(.02, .22, noise(float2(run / 150, k.y / 60 + lay), 3).x);
    for (int j = -1; j <= 1; j++) {
      float id = id0 + j + big * 300 + lay * 1711; float2 h1 = hash2(id), h2 = hash2(id + 71.3);
      if (h2.y > (lay ? .62 : .72)) continue;
      float R = (lay ? mix(.45, 1.1, h2.x) : mix(1.7, 6.2, h2.x * h2.x)) * mix(.62, 1.0, big) * (lay ? gather : 1);
      if (R < .3) continue;
      float2 o = float2(run - (id0 + j + .15 + .7 * h1.x) * cell, k.y - (h1.y * 2 - 1) * mix(5.0, 31.0, big) - sin(t * .22 + id) * 2.5);
      if (dot(o, o) > R * R * 6 + 12) continue;
      float ang = t * (.07 + .12 * h1.x) * (h1.y > .5 ? 1 : -1) + id, e = -99, e2 = -99; float2 sunv = float2(dot(float2(-.2, -.98), fs), dot(float2(-.2, -.98), fl));
      for (int n = 0; n < 6; n++) {
        float2 r = hash2(id * 3.3 + n * 19.7); float th = ang + (n + r.x * .75) * 1.0472; float2 dir = float2(cos(th), sin(th)); float rad = R * (.62 + .62 * r.y);
        e = max(e, dot(o, dir) - rad); e2 = max(e2, dot(o + sunv * .9, dir) - rad);
      }
      float body = smoothstep(.32, -.32, e);
      c *= 1 - .5 * smoothstep(.8, -.6, e2) * (1 - body);
      float3 ic = mix(float3(.72, .81, .90), float3(.93, .96, .99), saturate(.5 + noise(o * .55 + id, 1).x * 1.6)) + smoothstep(-1.1, -.1, e) * saturate(dot(normalize(o + 1e-4), sunv)) * .16 - smoothstep(-1.1, -.1, e) * saturate(-dot(normalize(o + 1e-4), sunv)) * .22;
      c = mix(c, ic, body * (lay ? .70 : .88));
    }
  }

  // 额度的冰：用得越多，从两岸往中间封得越满
  if (u.ice > .001 && big > .5) {
    float zone = smoothstep(-40.0, 30.0, k.x) * (1 - smoothstep(250.0, 345.0, k.x));
    float3 n1 = noise(float2(k.x, k.y) / 15, 2.0), n2 = noise(float2(k.x, k.y) / 4.2, 5.0);
    float e = bank - (u.ice * 38 * zone + (n1.x * 13 + n2.x * 3.2) * smoothstep(0.0, .15, u.ice * zone) - (1 - zone) * 9);
    float body = smoothstep(.7, -.7, e);
    // 裂纹
    float2 cp = float2(k.x, k.y) / 17, ci = floor(cp); float f1 = 9, f2 = 9;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) { float2 n = ci + float2(x, y), o = n + hash2(n.x * 17.1 + n.y * 91.7) - cp; float dd = dot(o, o); if (dd < f1) { f2 = f1; f1 = dd; } else if (dd < f2) f2 = dd; }
    float crack = smoothstep(.055, .0, sqrt(f2) - sqrt(f1));
    float3 ic = mix(float3(.71, .80, .89), float3(.90, .94, .98), smoothstep(-.42, .40, n1.x * .8 + n2.x * .22));
    ic = mix(ic, clean.sample(s, p / full).rgb + .28, .22 * smoothstep(-14.0, 0.0, e));
    ic = mix(ic, float3(.97, .985, 1), crack * .38) + smoothstep(1.6, .2, abs(e + .8)) * .14;
    c *= 1 - .42 * smoothstep(4.0, 0.0, e) * (1 - body);
    c = mix(c, ic, body * .93);
  }
  return float4(saturate(c) * m, m);
}
"""

struct WaterUniforms {
  var t: Float = 0, scale: Float = 2, ice: Float = 0, pad: Float = 0, boat = SIMD4<Float>()
  var s0 = SIMD4<Float>(), s1 = SIMD4<Float>(), s2 = SIMD4<Float>(), s3 = SIMD4<Float>(), s4 = SIMD4<Float>()
  var s5 = SIMD4<Float>(), s6 = SIMD4<Float>(), s7 = SIMD4<Float>(), s8 = SIMD4<Float>(), s9 = SIMD4<Float>()
}

final class Water {
  let pipe: MTLRenderPipelineState, fire: MTLRenderPipelineState, tiles: MTLBuffer, count: Int
  let map: MTLTexture, mask: MTLTexture
  var clean: MTLTexture
  var t = 0.0, ice: CGFloat = 0, running = [Int: CGFloat]()

  init(_ wall: NSImage) {
    let gpu = GPU.shared, dev = gpu.device, full = NSSize(width: 1512, height: 982)
    let lib = try! dev.makeLibrary(source: waterShader + fireShader, options: nil), d = MTLRenderPipelineDescriptor()
    d.vertexFunction = lib.makeFunction(name: "wv"); d.fragmentFunction = lib.makeFunction(name: "wf")
    d.colorAttachments[0].pixelFormat = .bgra8Unorm
    pipe = try! dev.makeRenderPipelineState(descriptor: d)
    d.vertexFunction = lib.makeFunction(name: "fv"); d.fragmentFunction = lib.makeFunction(name: "ff"); fire = try! dev.makeRenderPipelineState(descriptor: d)
    clean = gpu.texture(full, scale: 2, mips: false) { wall.draw(in: NSRect(origin: .zero, size: full), from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil) }
    let md = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba32Float, width: 756, height: 491, mipmapped: false)
    let m = dev.makeTexture(descriptor: md)!; map = m
    let raw = try! Data(contentsOf: Bundle.main.url(forResource: "河", withExtension: "bin")!)
        raw.withUnsafeBytes { m.replace(region: MTLRegionMake2D(0, 0, 756, 491), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: 756 * 16) }
    let img = NSBitmapImageRep(data: try! Data(contentsOf: Bundle.main.url(forResource: "水", withExtension: "png")!))!
    let kd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: img.pixelsWide, height: img.pixelsHigh, mipmapped: false)
    mask = dev.makeTexture(descriptor: kd)!
    let px = img.bitmapData!, row = img.bytesPerRow, wide = img.pixelsWide, high = img.pixelsHigh
    mask.replace(region: MTLRegionMake2D(0, 0, wide, high), mipmapLevel: 0, withBytes: px, bytesPerRow: row)
    // 只画有水的小格子，雪地不花力气
    var list = [SIMD2<Float>]()
    for y in 0..<41 { for x in 0..<63 {
      cell: for j in stride(from: y * 48, to: min(y * 48 + 48, high), by: 2) { for i in stride(from: x * 48, to: min(x * 48 + 48, wide), by: 2)
      where px[j * row + i] > 0 { list.append([Float(x * 24), Float(y * 24)]); break cell } }
    } }
    count = list.count; tiles = dev.makeBuffer(bytes: list, length: list.count * 8)!
  }

  /// 小船跟着水轻轻摆：位移和转角
  var sway: (x: CGFloat, y: CGFloat, a: CGFloat) {
    (CGFloat(sin(t * 0.61) * 1.1 + sin(t * 0.97 + 1) * 0.5), CGFloat(sin(t * 0.47 + 2) * 0.9), CGFloat(sin(t * 0.53) * 0.020 + sin(t * 0.83 + 1) * 0.011))
  }

  func burn(_ x: MTLTexture, heat: CGFloat, ember: CGFloat, night: CGFloat, into b: MTLCommandBuffer) {
    let p = MTLRenderPassDescriptor()
    p.colorAttachments[0].texture = x; p.colorAttachments[0].loadAction = .clear; p.colorAttachments[0].storeAction = .store
    p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
    guard let e = b.makeRenderCommandEncoder(descriptor: p) else { return }
    var u = [SIMD4<Float>(Float(t), Float(heat), Float(ember), Float(night)), SIMD4<Float>(Float((Camp.blaze.minX - Camp.fire.x) / Camp.zoom), Float((Camp.blaze.minY - Camp.fire.y) / Camp.zoom), Float(Camp.blaze.width / Camp.zoom), Float(Camp.blaze.height / Camp.zoom))]
    e.setRenderPipelineState(fire); e.setVertexBytes(&u, length: 32, index: 0); e.setFragmentBytes(&u, length: 32, index: 0)
    e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4); e.endEncoding()
  }

  /// 河道拆成五块，每帧只重画、重贴这五块，不碰整张屏
  static let parts = [NSRect(x: 456, y: 0, width: 314, height: 330), NSRect(x: 610, y: 330, width: 160, height: 290), NSRect(x: 350, y: 620, width: 420, height: 362),
    NSRect(x: 770, y: 300, width: 410, height: 330), NSRect(x: 1180, y: 0, width: 332, height: 400)]

  func render(_ to: [(MTLTexture, NSRect)], _ done: (MTLCommandBuffer) -> Void) {
    guard let b = GPU.shared.queue.makeCommandBuffer() else { return }
    var u = WaterUniforms(); u.t = Float(t); u.ice = Float(ice); let w = sway
    u.boat = [Float(RiverView.boat.x + w.x), Float(RiverView.boat.y + w.y), Float(w.a), 0]
    let slots = [\WaterUniforms.s0, \.s1, \.s2, \.s3, \.s4, \.s5, \.s6, \.s7, \.s8, \.s9]
    for (i, v) in running where i < slots.count { u[keyPath: slots[i]] = [Float(bends[i].x), Float(bends[i].y), Float(v), 0] }
    for (x, r) in to {
      let p = MTLRenderPassDescriptor()
      p.colorAttachments[0].texture = x; p.colorAttachments[0].loadAction = .clear; p.colorAttachments[0].storeAction = .store
      p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
      guard let e = b.makeRenderCommandEncoder(descriptor: p) else { continue }
      var view = SIMD4<Float>(Float(r.minX), Float(r.minY), Float(r.width), Float(r.height))
      e.setRenderPipelineState(pipe)
      e.setVertexBuffer(tiles, offset: 0, index: 0); e.setVertexBytes(&view, length: 16, index: 1)
      e.setFragmentBytes(&u, length: MemoryLayout<WaterUniforms>.stride, index: 0)
      for (i, x) in [clean, map, mask].enumerated() { e.setFragmentTexture(x, index: i) }
      e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count); e.endEncoding()
    }
    done(b)
  }
}

/// 天色：按太阳高度走，白天是照片原样，傍晚一层暖光，入夜压成月下的蓝。返回预乘过的颜色和浓度
func sky(_ d: Date) -> SIMD4<Float> {
  let c = Calendar.current.dateComponents([.hour, .minute], from: d), n = Double(Calendar.current.ordinality(of: .day, in: .year, for: d) ?? 1)
  let h = Double(c.hour!) + Double(c.minute!) / 60, dec = -23.44 * cos(2 * .pi * (n + 10) / 365) * .pi / 180, lat = 30.0 * .pi / 180
  let alt = asin(sin(lat) * sin(dec) + cos(lat) * cos(dec) * cos((h - 12) * 15 * .pi / 180)) * 180 / .pi
  let key: [(Double, SIMD4<Float>)] = [(-13, [0.045, 0.080, 0.190, 0.64]), (-5, [0.17, 0.22, 0.42, 0.50]), (0.5, [0.86, 0.48, 0.42, 0.27]), (8, [1, 0.70, 0.42, 0.13]), (18, [1, 0.80, 0.55, 0])]
  var v = key[0].1
  for i in 1..<key.count where alt > key[i - 1].0 {
    let t = Float(min(1, (alt - key[i - 1].0) / (key[i].0 - key[i - 1].0))); v = key[i - 1].1 + (key[i].1 - key[i - 1].1) * t
  }
  return [v.x * v.w, v.y * v.w, v.z * v.w, v.w]
}

/// 桌面上的活水。看不见（被窗口盖满、锁屏）、减弱动态效果、省电模式时停在当前一帧
final class WaterView: NSView {
  let water: Water, deck: NSView
  private let blaze = CAMetalLayer(), lantern = CAGradientLayer()
  var heat: CGFloat = 0, ember: CGFloat = 0, note = false
  private var hot: CGFloat = 0, warm: CGFloat = 0
  private let boat = CALayer(), glow = CAGradientLayer(), tint = CALayer()
  private var link: CADisplayLink?, last: CFTimeInterval = 0, freeze: CGFloat = 0
  private var parts = [(CAMetalLayer, NSRect)]()
  var ice: CGFloat = 0, running = Set<Int>()
  var lit = false { didSet { if lit != oldValue { dress() } } }
  var sky = SIMD4<Float>() { didSet {
    if sky == oldValue { return }
    let a = max(0.0001, CGFloat(sky.w)); tint.isHidden = sky.w < 0.004
    tint.backgroundColor = CGColor(srgbRed: CGFloat(sky.x) / a, green: CGFloat(sky.y) / a, blue: CGFloat(sky.z) / a, alpha: CGFloat(sky.w))
  } }

  init(_ wall: NSImage, frame: NSRect, backing: CGFloat) {
    water = Water(wall); deck = NSView(frame: frame)
    super.init(frame: frame)
    let (k, dx, dy) = RiverView.fit(frame.size)
    layer = CALayer(); wantsLayer = true
    for r in Water.parts {
      let l = CAMetalLayer()
      l.device = GPU.shared.device; l.pixelFormat = .bgra8Unorm; l.isOpaque = false; l.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
      l.contentsScale = backing; l.maximumDrawableCount = 2; l.drawableSize = CGSize(width: r.width * k * backing, height: r.height * k * backing)
      l.frame = CGRect(x: dx + r.minX * k, y: frame.height - dy - r.maxY * k, width: r.width * k, height: r.height * k)
      layer!.addSublayer(l); parts.append((l, r))
    }
    let root = CALayer(); deck.layer = root; deck.wantsLayer = true
    boat.bounds = CGRect(x: 0, y: 0, width: 116 * k, height: 116 * k); boat.contentsScale = backing; boat.minificationFilter = .trilinear
    glow.type = .radial; glow.startPoint = CGPoint(x: 0.5, y: 0.5); glow.endPoint = CGPoint(x: 1, y: 1)
    glow.colors = [CGColor(srgbRed: 1, green: 0.30, blue: 0.12, alpha: 0.55), CGColor(srgbRed: 1, green: 0.24, blue: 0.08, alpha: 0.14), CGColor(srgbRed: 1, green: 0.2, blue: 0.05, alpha: 0)]
    glow.locations = [0, 0.35, 1]
    tint.frame = root.bounds; tint.isHidden = true
    blaze.device = GPU.shared.device; blaze.pixelFormat = .bgra8Unorm; blaze.isOpaque = false; blaze.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    blaze.contentsScale = backing; blaze.maximumDrawableCount = 2; blaze.isHidden = true
    let r = Camp.blaze; blaze.drawableSize = CGSize(width: r.width * k * backing, height: r.height * k * backing)
    blaze.frame = CGRect(x: dx + r.minX * k, y: frame.height - dy - r.maxY * k, width: r.width * k, height: r.height * k)
    // 帐篷里的灯：备忘里有东西，天黑后透出光来
    lantern.type = .radial; lantern.startPoint = glow.startPoint; lantern.endPoint = glow.endPoint; lantern.locations = [0, 0.45, 1]
    lantern.colors = [0.85, 0.32, 0].map { CGColor(srgbRed: 1, green: 0.70, blue: 0.34, alpha: $0) }
    lantern.bounds = CGRect(x: 0, y: 0, width: 74 * Camp.zoom * k, height: 60 * Camp.zoom * k); lantern.position = CGPoint(x: dx + (Camp.tent.x - 6) * k, y: frame.height - dy - (Camp.tent.y + 6) * k)
    lantern.opacity = 0
    root.addSublayer(boat); root.addSublayer(tint); root.addSublayer(lantern); root.addSublayer(glow); root.addSublayer(blaze)
    dress(); NotificationCenter.default.addObserver(self, selector: #selector(pace), name: NSWindow.didChangeOcclusionStateNotification, object: nil)
  }
  required init?(coder: NSCoder) { nil }

  private func dress() {
    CATransaction.begin(); CATransaction.setDisableActions(true)
    boat.contents = RiverView.art[lit ? "船_灯" : "船"]?.cgImage(forProposedRect: nil, context: nil, hints: nil); glow.isHidden = !lit
    CATransaction.commit()
  }

  /// 该动就动，该停就停；停之前补一帧，画面总是最新的
  @objc func pace() {
    let move = App.on("flow") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled
    let seen = window?.occlusionState.contains(.visible) ?? true
    if move && seen {
      guard link == nil else { return }
      if water.t > 3600 { water.t = 0 }   // 数太大水纹会抖；趁刚才没人看见时归零
      last = 0; link = displayLink(target: self, selector: #selector(tick)); link?.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 24)
      link?.add(to: .main, forMode: .common)
    } else {
      stop(); if seen { freeze = ice; hot = heat; warm = ember; water.running = Dictionary(uniqueKeysWithValues: running.map { ($0, 0) }); draw() }
    }
  }
  func stop() { link?.invalidate(); link = nil }

  @objc private func tick(_ l: CADisplayLink) {
    let dt = last == 0 ? 1.0 / 30 : min(0.1, l.timestamp - last); last = l.timestamp
    water.t += dt; if water.t > 14400 { water.t = 0 }
    freeze += (ice - freeze) * CGFloat(min(1, dt * 0.55))   // 冰是慢慢结上来的
    for i in 0..<10 { let v = water.running[i] ?? 0, to: CGFloat = running.contains(i) ? 1 : 0; water.running[i] = v + (to - v) * CGFloat(min(1, dt * 1.6)) }
    hot += (heat - hot) * CGFloat(min(1, dt * 1.1)); warm += (ember - warm) * CGFloat(min(1, dt * 0.8))
    draw()
  }

  private func draw() {
    water.ice = freeze
    let ds = parts.compactMap { l, r in l.nextDrawable().map { ($0, r) } }
    let night = CGFloat(sky.w) / 0.64, on = hot > 0.01 || warm > 0.01, f = on ? blaze.nextDrawable() : nil
    water.render(ds.map { ($0.0.texture, $0.1) }) { b in
      if let f { water.burn(f.texture, heat: hot, ember: warm, night: night, into: b); b.present(f) }
      ds.forEach { b.present($0.0) }; b.commit()
    }
    let (k, dx, dy) = RiverView.fit(deck.bounds.size), w = water.sway, H = deck.bounds.height
    CATransaction.begin(); CATransaction.setDisableActions(true)
    blaze.isHidden = !on; lantern.opacity = note ? Float(max(0, night - 0.35) / 0.65) * 0.9 : 0
    boat.position = CGPoint(x: dx + (RiverView.boat.x + w.x) * k, y: H - dy - (RiverView.boat.y + w.y) * k)
    boat.transform = CATransform3DMakeRotation(-w.a, 0, 0, 1)
    if lit {
      // 灯火：小幅明灭，天黑后照得更远
      let f = 1 + 0.10 * CGFloat(sin(water.t * 2.3) * 0.6 + sin(water.t * 5.1) * 0.4), R = (15 + 46 * night) * f * k
      let ox = RiverView.lamp.x - RiverView.boat.x, oy = RiverView.lamp.y - RiverView.boat.y, x = ox * cos(w.a) - oy * sin(w.a), y = ox * sin(w.a) + oy * cos(w.a)
      glow.bounds = CGRect(x: 0, y: 0, width: R * 2, height: R * 2)
      glow.position = CGPoint(x: dx + (RiverView.boat.x + w.x + x) * k, y: H - dy - (RiverView.boat.y + w.y + y) * k)
      glow.opacity = Float(0.62 + 0.38 * night)
    }
    CATransaction.commit()
  }
}
