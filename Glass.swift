// 冰玻璃：折射底下的壁纸，像水一样淌开和收回。坐标都是壁纸上的点（1512×982，左上角为原点）
import AppKit
import Metal
import QuartzCore

let shader = """
#include <metal_stdlib>
using namespace metal;
struct U {
  float4 rect, pill, panel, btn, night, live;
  float2 org, seed, off, bead, mouse;
  float scale, radius, seedR, neck, pillA, panelA, open, hover, press, alpha, lamp, btnHover, time, fog;
};
// “正在做”的记号：一点水滴，水圈不停往外荡。和石头边上的水圈是同一个意思
static float4 ripple(float2 p, float2 o, float t) {
  float r = length(p - o), a = smoothstep(3.9, 3.1, r);
  for (int i = 0; i < 2; i++) { float f = fract(t / 2.2 + i * .5); a = max(a, smoothstep(1.25, .25, abs(r - 3 - f * 8.5)) * (1 - f) * .85); }
  return float4(.10, .37, .70, 1) * a;
}
struct V { float4 pos [[position]]; };
vertex V vs(uint i [[vertex_id]]) { V o; o.pos = float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); return o; }

static float box(float2 p, float4 r, float c) {
  float2 q = abs(p - r.xy - r.zw / 2) - r.zw / 2 + c;
  return length(max(q, 0)) + min(max(q.x, q.y), 0.0) - c;
}
static float sd(float2 p, constant U &u) {
  float a = box(p, u.rect, u.radius);
  if (u.seedR < 0.05) return a;
  float b = length(p - u.seed) - u.seedR, h = clamp(0.5 + 0.5 * (b - a) / u.neck, 0.0, 1.0);
  return mix(b, a, h) - u.neck * h * (1 - h);
}
fragment float4 fs(V in [[stage_in]], constant U &u [[buffer(0)]],
    texture2d<float> wall [[texture(0)]], texture2d<float> pillT [[texture(1)]], texture2d<float> panelT [[texture(2)]]) {
  constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge);
  constexpr sampler z(filter::linear, mip_filter::linear, address::clamp_to_zero);
  const float2 full = float2(1512, 982);
  float2 p = u.org + in.pos.xy / u.scale;
  float d = sd(p, u);
  float2 g = float2(sd(p + float2(.5, 0), u) - sd(p - float2(.5, 0), u), sd(p + float2(0, .5), u) - sd(p - float2(0, .5), u));
  g /= max(length(g), 1e-4);

  // 影子：太阳在画面上方，影子落向下方，颜色取雪地阴影的蓝
  float lift = 1 + u.hover * .35 - u.press * .5;
  float sh = smoothstep(15.0, -9.0, sd(p - float2(1.5, 9) * lift, u)) * .30 + smoothstep(4.0, -2.0, sd(p - float2(.4, 2), u)) * .20;
  float3 shade = float3(.23, .31, .47);

  // 厚度：边缘像一圈凸起的水面，越靠边折得越厉害，红绿蓝折射率略有差别
  float bevel = min(17.0, u.radius), e = 1 - clamp(-d / bevel, 0.0, 1.0);
  float bend = pow(e, 2.1) * 30;
  float2 mid = u.rect.xy + u.rect.zw / 2, q = mid + (p - mid) * .965;
  float frost = mix(1.9, 8.5, u.open) * (1 - e * e);
  float lod = log2(max(frost * 1.1, 1.0));
  float3 c = 0;
  for (int i = 0; i < 12; i++) {
    float a = i * 2.39996, r = sqrt((i + .5) / 12) * frost;
    float2 o = q + float2(cos(a), sin(a)) * r;
    c.r += wall.sample(s, (o - g * bend) / full, level(lod)).r;
    c.g += wall.sample(s, (o - g * bend * 1.10) / full, level(lod)).g;
    c.b += wall.sample(s, (o - g * bend * 1.20) / full, level(lod)).b;
  }
  c /= 12;
  c = c * (1 - u.night.a) + u.night.rgb;   // 和窗外同一个天色；天黑时冰面更白一点，字才看得清
  c = mix(c, float3(.955, .97, .99), mix(.16 + .52 * u.night.a, .60 + .22 * u.night.a + u.fog, u.open) * (1 - pow(e, 1.6)));

  // 冰的边：迎光一面亮，厚处透一点青
  float up = dot(g, normalize(float2(-.28, -.96)));
  c *= mix(float3(1), float3(.60, .74, .86), pow(e, 3.2) * (.50 + .30 * max(up, 0.0)));
  c += pow(e, 2.4) * pow(max(-up, 0.0), 1.5) * .34;
  float line = smoothstep(1.5, .1, abs(d + 1.0));
  c += line * (.16 + .85 * pow(max(up, 0.0), 2.0) + .50 * pow(max(-up, 0.0), 3.0));
  float band = smoothstep(2.2, .0, abs(d + 5.5)) * pow(max(up, 0.0), 6.0);
  c += band * .22;
  float2 m = p - u.mouse;
  c += exp(-dot(m, m) / 4200) * u.hover * (.13 - .07 * u.open);

  // 封在冰里的灯
  if (u.lamp > .01) {
    float r = length(p - u.bead);
    c = mix(c, float3(.98, .16, .07), (exp(-r * r / 420) * .42 + exp(-r / 34) * .16) * u.lamp);
    float ball = smoothstep(5.6, 4.6, r);
    float3 fire = mix(float3(1, .50, .30), float3(.80, .07, .03), smoothstep(0.0, 5.5, length(p - u.bead + float2(1.2, 1.8))));
    c = mix(c, fire, ball * u.lamp);
  }

  // 详情里的小按钮：嵌在大玻璃上的一粒
  if (u.panelA > .01) {
    float b = box(p, u.btn, u.btn.w / 2), k = u.panelA;
    float bi = smoothstep(.5, -.5, b), be = 1 - clamp(-b / 9, 0.0, 1.0);
    float byl = dot(normalize(float2(box(p + float2(.5, 0), u.btn, u.btn.w / 2) - box(p - float2(.5, 0), u.btn, u.btn.w / 2),
                                     box(p + float2(0, .5), u.btn, u.btn.w / 2) - box(p - float2(0, .5), u.btn, u.btn.w / 2)) + 1e-5), float2(-.28, -.96));
    c = mix(c, c * float3(.70, .78, .88) * (1 - .12 * u.btnHover), smoothstep(5.0, -1.0, box(p - float2(.4, 2.4), u.btn, u.btn.w / 2)) * (1 - bi) * .45 * k);
    float3 bc = mix(c, float3(1), .42 + .30 * u.btnHover);
    bc *= mix(float3(1), float3(.70, .82, .91), pow(be, 3.0) * .5);
    bc += smoothstep(1.3, .1, abs(b + .8)) * (.10 + .7 * pow(max(byl, 0.0), 2.0));
    c = mix(c, bc, bi * k);
  }

  // 字：从一团水汽凝成清楚的笔画
  float4 t1 = pillT.sample(z, (p - u.off - u.pill.xy) / u.pill.zw, level((1 - u.pillA) * 4.2)) * smoothstep(0.0, .8, u.pillA);
  float rise = (1 - u.panelA) * 7;
  float4 t2 = panelT.sample(z, (p - float2(0, rise) - u.panel.xy) / u.panel.zw, level((1 - u.panelA) * 4.2)) * smoothstep(0.0, .8, u.panelA);
  c = c * (1 - t1.a) + t1.rgb;
  c = c * (1 - t2.a) + t2.rgb;
  if (u.time >= 0) {
    float4 l = ripple(p, u.live.xy + u.off, u.time) * u.pillA; c = c * (1 - l.a) + l.rgb;
    l = ripple(p, u.live.zw + float2(0, rise), u.time) * u.panelA; c = c * (1 - l.a) + l.rgb;
  }

  float in_ = clamp(.5 - d * u.scale, 0.0, 1.0);
  return float4(saturate(c) * in_ + shade * sh * (1 - in_), in_ + sh * (1 - in_)) * u.alpha;
}
"""

struct Uniforms {
  var rect = SIMD4<Float>(), pill = SIMD4<Float>(), panel = SIMD4<Float>(), btn = SIMD4<Float>(), night = SIMD4<Float>(), live = SIMD4<Float>()
  var org = SIMD2<Float>(), seed = SIMD2<Float>(), off = SIMD2<Float>(), bead = SIMD2<Float>(), mouse = SIMD2<Float>()
  var scale: Float = 2, radius: Float = 0, seedR: Float = 0, neck: Float = 1, pillA: Float = 0, panelA: Float = 0
  var open: Float = 0, hover: Float = 0, press: Float = 0, alpha: Float = 1, lamp: Float = 0, btnHover: Float = 0, time: Float = -1, fog: Float = 0
}

final class GPU {
  static let shared = GPU()
  let device = MTLCreateSystemDefaultDevice()!
  let queue: MTLCommandQueue, pipe: MTLRenderPipelineState
  var wall: MTLTexture!, night = SIMD4<Float>()
  init() {
    queue = device.makeCommandQueue()!
    let lib = try! device.makeLibrary(source: shader, options: nil), d = MTLRenderPipelineDescriptor()
    d.vertexFunction = lib.makeFunction(name: "vs"); d.fragmentFunction = lib.makeFunction(name: "fs")
    d.colorAttachments[0].pixelFormat = .bgra8Unorm
    pipe = try! device.makeRenderPipelineState(descriptor: d)
  }

  /// 把一段绘制变成带多级模糊的贴图
  func texture(_ size: NSSize, scale: CGFloat, mips: Bool = true, _ draw: () -> Void) -> MTLTexture {
    let w = max(1, Int(size.width * scale)), h = max(1, Int(size.height * scale))
    let c = canvas(w, h)
    c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: mips)
    let t = device.makeTexture(descriptor: d)!
    t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: c.data!, bytesPerRow: c.bytesPerRow)
    if t.mipmapLevelCount > 1, let b = queue.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() {
      e.generateMipmaps(for: t); e.endEncoding(); b.commit()
    }
    return t
  }

  func canvas(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
  }

  func render(_ g: Glass, _ u: Uniforms, to t: MTLTexture, _ done: (MTLCommandBuffer) -> Void) {
    let p = MTLRenderPassDescriptor()
    p.colorAttachments[0].texture = t; p.colorAttachments[0].loadAction = .clear; p.colorAttachments[0].storeAction = .store
    p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
    guard let b = queue.makeCommandBuffer(), let e = b.makeRenderCommandEncoder(descriptor: p) else { return }
    var u = u; u.night = night
    e.setRenderPipelineState(pipe)
    e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
    for (i, x) in [wall, g.pillT, g.panelT].enumerated() { e.setFragmentTexture(x, index: i) }
    e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
    done(b)
  }
}

struct Spring {
  var x: CGFloat = 0, v: CGFloat = 0, to: CGFloat = 0
  let k: CGFloat, c: CGFloat
  /// 周期（秒）和阻尼比：阻尼小于 1 会晃一下再停
  init(_ period: CGFloat, _ damp: CGFloat) { let w = 2 * .pi / period; k = w * w; c = 2 * damp * w }
  mutating func step(_ dt: CGFloat) { v += (k * (to - x) - c * v) * dt; x += v * dt }
  mutating func snap() { x = to; v = 0 }
  var still: Bool { abs(to - x) < 0.0008 && abs(v) < 0.004 }
}

/// 自己画内容的详情：额度、写一句
struct Sheet {
  var panel: NSRect, btn = NSRect.zero, label = "", room: NSRect? = nil, spots = [(NSRect, String, () -> Void)]()
  var paint: () -> Void
}

/// 一片玻璃。born：从源头（船灯或石头）滴出来；open：从胶囊淌成详情
final class Glass {
  let stop: Stop, seedR: CGFloat, lamp: Bool, right: Bool
  private(set) var source: NSPoint, area: NSRect
  private(set) var pill: NSRect, panel: NSRect, btn: NSRect
  private(set) var pillT: MTLTexture, panelT: MTLTexture, sheet: Sheet?
  private var top = Spring(0.42, 0.86)
  private let beadX: CGFloat
  private var born = Spring(0.80, 0.80), wide = Spring(0.56, 0.62), tall = Spring(0.42, 0.60)
  private var openW = Spring(0.50, 0.74), openH = Spring(0.64, 0.80)
  private var hover = Spring(0.35, 1), press = Spring(0.22, 0.7), btnHover = Spring(0.25, 1)
  private var pillA = Spring(0.34, 1), panelA = Spring(0.46, 1), mx = Spring(0.30, 0.9), my = Spring(0.30, 0.9)
  private(set) var isOpen = false, leaving = false
  /// 从正中往两边淌，不分左右
  var mid = false
  /// 摊开时再起一层雾：卡片小，底下的河沟透上来会像脏
  var fog: Float = 0
  var over = false { didSet { hover.to = over ? 1 : 0 } }
  var overBtn = false { didSet { btnHover.to = overBtn ? 1 : 0 } }

  /// anchor：胶囊的左上角（right 为真时是右上角）
  init(_ s: Stop, source: NSPoint, seedR: CGFloat, anchor: NSPoint, right: Bool, lamp: Bool, sheet: Sheet? = nil) {
    stop = s; self.sheet = sheet; self.source = source; self.seedR = seedR; self.lamp = lamp; self.right = right
    let big = s.id == "fire", pad: CGFloat = lamp && s.ask != nil ? 78 : big ? 24 : s.running ? 40 : 19, h: CGFloat = lamp || big ? 46 : 38
    let head = text(lamp ? s.ask ?? s.title : s.title, song(big ? 19 : lamp ? 17 : 15), ink, line: lamp || big ? 24 : 21)
    let tw = min(lamp ? 340 : 230, ceil(head.size().width) + 2), pw = tw + pad + (lamp ? 26 : big ? 24 : 19)
    pill = NSRect(x: right ? anchor.x - pw : anchor.x, y: anchor.y, width: pw, height: h)

    let title = text(s.title, song(19, bold: true), ink, line: 27)
    let body = text((s.running && !s.agy && !s.recap.isEmpty ? "上一轮：" : "") + s.recap, song(14.5), s.running ? soft : ink, line: 25), ask = s.ask.map { text($0, song(15.5, bold: true), red, line: 26) }
    let go = text(s.go, song(14, bold: true), ink, line: 20)
    let time = text((s.agy ? "反重力  " : "") + (s.running ? "正在做" : (s.ask == nil ? "停在 " : "") + when(s.time)), song(s.running ? 14 : 13, bold: s.running), s.running ? NSColor(srgbRed: 0.07, green: 0.27, blue: 0.53, alpha: 1) : soft, line: 18), gw = ceil(go.size().width) + 34
    let left: CGFloat = lamp ? 60 : 26, w: CGFloat = s.ask != nil ? 396 : 330, aw = w - gw - 18
    let bh = s.recap.isEmpty ? 0 : min(100, height(body, w)), ah = max(32, ask.map { min(52, height($0, aw)) } ?? 0)
    let foot = 55 + bh + (bh > 0 ? 14 : 4), ww = left + w + 26, hh = foot + ah + 20
    let px = min(max(right ? pill.maxX - ww : pill.minX, 24), 1512 - 24 - ww)
    // 展开后不能盖住源头：船边的往右岸上淌，石头边的往石头下方淌
    if let sheet { panel = sheet.panel } else if lamp { panel = NSRect(x: source.x + 27, y: min(source.y - 16, 982 - 24 - hh), width: ww, height: hh) } else {
      let hides = px - 14 < source.x && source.x < px + ww + 14
      panel = NSRect(x: px, y: hides ? source.y + 25 : pill.minY, width: ww, height: hh)
    }
    btn = sheet?.btn ?? NSRect(x: panel.minX + left + w - gw, y: panel.minY + foot + (ah - 32) / 2, width: gw, height: 32)
    beadX = 30
    area = pill.union(sheet?.room ?? panel).union(panel).union(NSRect(x: source.x - 20, y: source.y - 20, width: 40, height: 40)).insetBy(dx: -46, dy: -46)

    let cut: NSString.DrawingOptions = [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
    pillT = GPU.shared.texture(pill.size, scale: 2) {
      head.draw(with: NSRect(x: pad, y: (h - (lamp || big ? 24 : 21)) / 2, width: tw, height: 24), options: cut)
    }
    let b = btn.offsetBy(dx: -panel.minX, dy: -panel.minY)
    panelT = GPU.shared.texture(panel.size, scale: 2) {
      if let sheet { Glass.lay(sheet, s.go); return }
      let tw = ceil(time.size().width)
      title.draw(with: NSRect(x: left, y: 20, width: ask == nil ? w : w - tw - 14, height: 27), options: cut)
      body.draw(with: NSRect(x: left, y: 55, width: w, height: bh), options: cut)
      if s.running {
        // 蓝色标签：水滴由着色器画，会动
        let since = text(when(s.time).replacingOccurrences(of: "今天 ", with: "") + " 开始", song(13), soft, line: 18), chip = NSRect(x: left - 4, y: b.midY - 15, width: tw + 48, height: 30)
        NSColor(srgbRed: 0.25, green: 0.55, blue: 0.88, alpha: 0.20).setFill(); NSBezierPath(roundedRect: chip, xRadius: 15, yRadius: 15).fill()
        time.draw(at: NSPoint(x: chip.minX + 32, y: b.midY - 9)); since.draw(at: NSPoint(x: chip.maxX + 10, y: b.midY - 9))
      } else if ask == nil {
        let o = NSBezierPath(ovalIn: NSRect(x: left + 1, y: b.midY - 4, width: 8, height: 8)); o.lineWidth = 1.3; soft.withAlphaComponent(0.7).setStroke(); o.stroke()
        time.draw(at: NSPoint(x: left + 17, y: b.midY - 9))
      } else { time.draw(at: NSPoint(x: left + w - tw, y: 26)) }
      if let ask { let h = min(52, height(ask, aw)); ask.draw(with: NSRect(x: left, y: foot + (ah - h) / 2, width: aw, height: h), options: cut) }
      go.draw(at: NSPoint(x: b.minX + 17, y: b.minY + 6))
    }
    top.x = panel.minY; top.to = top.x
    mx.x = pill.midX; my.x = pill.midY; mx.to = mx.x; my.to = my.x
    if !lamp { born = Spring(0.46, 0.9) }
    born.to = 1
  }

  static func lay(_ s: Sheet, _ go: String) {
    s.paint()
    if s.btn.width < 1 { return }
    let t = text(s.label.isEmpty ? go : s.label, song(14, bold: true), ink, line: 20)
    t.draw(at: NSPoint(x: s.btn.midX - s.panel.minX - ceil(t.size().width) / 2, y: s.btn.minY - s.panel.minY + 6))
  }
  /// 内容变了：重画字，玻璃的上沿跟着长高或变矮
  func refit(_ s: Sheet) {
    sheet = s; panel = s.panel; btn = s.btn; top.to = panel.minY
    if !isOpen { top.x = top.to }
    panelT = GPU.shared.texture(panel.size, scale: 2) { Glass.lay(s, stop.go) }
  }
  /// 接过另一片玻璃当前的样子：形状不动，字重新凝一次
  func take(_ o: Glass) {
    born = o.born; wide = o.wide; tall = o.tall; openW = o.openW; openH = o.openH; hover = o.hover; press = o.press; btnHover = o.btnHover
    mx = o.mx; my = o.my; isOpen = o.isOpen; over = o.over; overBtn = o.overBtn
    if isOpen { top.x = o.top.x; panelA.x = 0.25 } else { pillA.x = o.pillA.x }
  }
  /// 整片挪开一段
  func shift(_ d: NSPoint) {
    source.x += d.x; source.y += d.y; mx.x += d.x; mx.to += d.x; my.x += d.y; my.to += d.y; top.x += d.y; top.to += d.y
    pill = pill.offsetBy(dx: d.x, dy: d.y); panel = panel.offsetBy(dx: d.x, dy: d.y); area = area.offsetBy(dx: d.x, dy: d.y)
    if btn.width > 0 { btn = btn.offsetBy(dx: d.x, dy: d.y) }
  }
  func rename(_ t: String) {
    let head = text(t, song(19), ink, line: 24), tw = min(230, ceil(head.size().width) + 2)
    pill = NSRect(x: right ? pill.maxX - tw - 48 : pill.minX, y: pill.minY, width: tw + 48, height: pill.height)
    pillT = GPU.shared.texture(pill.size, scale: 2) {
      head.draw(with: NSRect(x: 24, y: (pill.height - 24) / 2, width: tw, height: 24), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
  }

  var target: NSRect { isOpen ? panel : pill }
  func toggle() { isOpen.toggle(); press.x = 1; openW.to = isOpen ? 1 : 0; openH.to = isOpen ? 1 : 0 }
  func leave() { leaving = true; if isOpen { toggle() }; over = false }
  func point(_ p: NSPoint) { mx.to = p.x; my.to = p.y }
  var gone: Bool { leaving && born.x < 0.03 }

  /// 走一小步；返回是否已经静止
  func step(_ dt: CGFloat) -> Bool {
    // 船灯：先滴下来，落稳了再淌开；石头：刚渗出头就往外淌。离开时倒过来
    if !leaving, born.x > (lamp ? 0.74 : 0.34) { wide.to = 1; tall.to = 1 }
    if leaving, openW.x < 0.25 { wide.to = 0; tall.to = 0; if wide.x < (lamp ? 0.16 : 0.42) { born.to = 0 } }
    pillA.to = !isOpen && !leaving && wide.x > 0.62 && openW.x < 0.45 ? 1 : 0
    panelA.to = isOpen && openH.x > 0.55 ? 1 : 0
    let all = [\Glass.born, \.wide, \.tall, \.openW, \.openH, \.hover, \.press, \.btnHover, \.pillA, \.panelA, \.mx, \.my, \.top]
    let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    var still = true
    for k in all {
      if calm { self[keyPath: k].snap() } else { for _ in 0..<4 { self[keyPath: k].step(dt / 4) } }
      still = still && self[keyPath: k].still
    }
    return still && !(leaving && !gone)
  }

  func uniforms(org: NSPoint, scale: CGFloat) -> Uniforms {
    func mix(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
    let b = born.x, hv = max(0, hover.x)
    // 指针靠近时，玻璃被轻轻吸过去一点
    let near = mid ? pill.midX : right ? pill.maxX - 12 : pill.minX + 12
    let c = NSPoint(x: mix(source.x, lamp ? pill.midX : mix(near, pill.midX, wide.x), b), y: mix(source.y, pill.midY, b))
    let pullX = max(-4, min(4, (mx.x - target.midX) * 0.03)) * hv, pullY = max(-3, min(3, (my.x - target.midY) * 0.05)) * hv
    let drop = lamp ? mix(9, 25, b) : mix(12, 24, b), fall = !lamp ? 0 : max(-5, min(7, born.v * 1.3)) * (1 - max(0, min(1, wide.x)))
    // 下落时水滴被拉长，落地时压扁
    let w = max(7, mix(drop - fall * 0.5, pill.width, wide.x)), h = max(7, mix(drop + fall, pill.height, tall.x)), sq = press.x * 1.6
    let ow = openW.x, oh = openH.x
    let x0 = c.x - w / 2 + (panel.minX - pill.minX) * ow + pullX + sq, x1 = c.x + w / 2 + (panel.maxX - pill.maxX) * ow + pullX - sq
    let y0 = c.y - h / 2 + (top.x - pill.minY) * oh + pullY + sq, y1 = c.y + h / 2 + (panel.maxY - pill.maxY) * oh + pullY - sq
    func f(_ r: NSRect) -> SIMD4<Float> { SIMD4(Float(r.minX), Float(r.minY), Float(r.width), Float(r.height)) }
    func f(_ p: NSPoint) -> SIMD2<Float> { SIMD2(Float(p.x), Float(p.y)) }
    var u = Uniforms()
    let r = NSRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    u.rect = f(r); u.pill = f(pill); u.panel = f(panel); u.btn = f(btn)
    u.org = f(org); u.scale = Float(scale)
    u.radius = Float(min(r.width / 2, r.height / 2, mix(pill.height / 2, 28, max(0, min(1, oh)))))
    u.seed = f(source); u.seedR = Float(max(0, seedR * (1 - b * 1.25))); u.neck = Float(max(1, (lamp ? 22 : 30) * (1 - b * 0.85)))
    u.off = f(NSPoint(x: (lamp ? c.x - pill.midX : 0) + pullX, y: c.y - pill.midY + pullY))
    // 刚滴出来时灯在水滴正中，铺开后停在左端
    u.bead = f(NSPoint(x: mix(r.midX, r.minX + beadX, max(0, min(1, wide.x))), y: mix(r.midY, r.minY + min(r.height / 2, 34), max(0, min(1, oh)))))
    u.mouse = f(NSPoint(x: mx.x, y: my.x))
    // 形状变的时候字先化开，形状定了再凝回来，不会被玻璃边切到
    let shut = max(0, min(1, 1 - max(ow, oh) * 3.2)), far = max(0, min(1, (min(ow, oh) - 0.62) / 0.33))
    u.pillA = Float(max(0, pillA.x) * shut); u.panelA = Float(max(0, panelA.x) * far); u.open = Float(min(1, oh))
    u.hover = Float(hv); u.press = Float(press.x); u.btnHover = Float(btnHover.x)
    u.alpha = Float(max(0, min(1, b * 9))); u.lamp = lamp && stop.ask != nil ? 1 : 0
    u.fog = fog
    if stop.running {
      u.live = SIMD4(Float(pill.minX + 22), Float(pill.midY), Float(btn.minX > 0 ? panel.minX + 38 : 0), Float(btn.midY))
      u.time = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.7 : Float(CACurrentMediaTime().truncatingRemainder(dividingBy: 2200))
    }
    return u
  }
}

/// 只在动的时候刷新画面；静止就停
final class GlassView: NSView {
  let glass: Glass, k: CGFloat
  var ended: () -> Void = {}
  private var link: CADisplayLink?, last: CFTimeInterval = 0
  private var metal: CAMetalLayer { layer as! CAMetalLayer }

  init(_ g: Glass, frame: NSRect, k: CGFloat, backing: CGFloat) {
    glass = g; self.k = k
    super.init(frame: frame)
    let l = CAMetalLayer()
    l.device = GPU.shared.device; l.pixelFormat = .bgra8Unorm; l.isOpaque = false; l.framebufferOnly = true
    l.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
    l.contentsScale = backing; l.drawableSize = CGSize(width: frame.width * backing, height: frame.height * backing)
    layer = l; wantsLayer = true
  }
  required init?(coder: NSCoder) { nil }

  func wake() {
    guard link == nil else { return }
    last = 0
    link = displayLink(target: self, selector: #selector(tick)); link?.add(to: .main, forMode: .common)
  }
  func stop() { link?.invalidate(); link = nil }

  @objc private func tick(_ l: CADisplayLink) {
    let dt = last == 0 ? 1.0 / 120 : min(1.0 / 30, l.timestamp - last); last = l.timestamp
    let still = glass.step(dt)
    if let d = metal.nextDrawable() {
      GPU.shared.render(glass, glass.uniforms(org: glass.area.origin, scale: k * metal.contentsScale), to: d.texture) { $0.present(d); $0.commit() }
    }
    // 正在做的水圈要一直荡：形状定了以后放慢到每秒 30 帧
    let alive = glass.stop.running && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && window?.occlusionState.contains(.visible) ?? true
    l.preferredFrameRateRange = still && alive ? CAFrameRateRange(minimum: 24, maximum: 30, preferred: 30) : CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
    if glass.gone { stop(); ended() } else if still, !alive { stop() }
  }
}
