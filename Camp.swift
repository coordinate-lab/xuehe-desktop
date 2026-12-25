// 营地：柴堆是待办，篝火是番茄钟，帐篷是备忘。东西存成两份 Markdown，手改、别的 agent 改都认
import AppKit

let fireShader = """
struct F { float4 pos [[position]]; float2 p; };
vertex F fv(uint v [[vertex_id]], constant float4 *u [[buffer(0)]]) {
  float2 q = float2(v & 1, v >> 1); F o; o.p = u[1].xy + q * u[1].zw; o.pos = float4(q.x * 2 - 1, 1 - q.y * 2, 0, 1); return o;
}
fragment float4 ff(F in [[stage_in]], constant float4 *u [[buffer(0)]]) {
  float t = u[0].x, heat = u[0].y, ember = u[0].z, night = u[0].w; float2 p = in.p, w = normalize(float2(.52, -.85)), n = float2(-w.y, w.x);
  float along = dot(p, w), side = dot(p, n), r = length(p); float3 c = 0; float a = 0;
  float live = smoothstep(0.0, .12, heat), beat = 1 + .10 * noise(float2(t * 3.1, 1), 0).x + .12 * noise(float2(t * 7.3, 4), 0).x;
  // 照在雪上的火光：中间亮，往外化开，没有边
  float R = (20 + 15 * heat + 15 * night) * beat, q0 = r / R, g = (1 / (1 + q0 * q0 * 1.6) - .10) * smoothstep(108.0, 30.0, r) * (.40 + .60 * heat) * live;
  g = max(g, 0.0) * (1 + .22 * noise(p / 9, t * .7).x);
  c += mix(float3(1, .42, .13), float3(1, .58, .26), exp(-q0 * q0)) * g * mix(.30, .66, night); a += g * mix(.20, .12, night);
  // 烟：顺风往右上飘，越远越散
  float wide = 3.5 + max(along, 0.0) * .20, bendy = noise(float2(along / 26 - t * .42, 2), t * .1).x * along * .30;
  float sm = noise(float2((side - bendy) / (4 + along * .05), along / 13 - t * 1.05), t * .22).x + .5 * noise(float2((side - bendy) / 2.4, along / 6 - t * 1.7), t * .4).x;
  float sa = exp(-pow((side - bendy) / wide, 2)) * smoothstep(3.0, 20.0, along) * smoothstep(112.0, 38.0, along) * smoothstep(-.30, .38, sm) * (.34 * live + .52 * ember);
  float3 sc = mix(float3(.47, .52, .61), float3(.40, .42, .50), night); c = c * (1 - sa) + sc * sa; a = a * (1 - sa) + sa;
  // 炭
  float coal = smoothstep(8.5, 3.0, r + 3 * noise(p / 2.6, t * .35).x) * (.45 + .9 * noise(p / 1.9 + 9, t * .8).x) * max(live, ember); coal = saturate(coal);
  c = c * (1 - coal) + float3(1, .27, .05) * coal; a = a * (1 - coal) + coal;
  // 火苗：从中间往外舔，顺风那边长一点；越往外越红越碎
  float size = (5.5 + 7.5 * heat) * live;
  if (size > .1) {
    float2 m = float2(along > 0 ? along * .60 : along * 1.25, side * 1.05); float l = length(m) / size;
    float2 out = p / max(r, .8), wr = float2(noise(p / 5.5 + 3, t * 1.3).x, noise(p / 5.5 + 11, t * 1.3).x) * 5;
    // 两拍交替往外推，纹路不会越拉越长
    float f0 = fract(t * 1.1), f1 = fract(t * 1.1 + .5), k0 = floor(t * 1.1) * 3.1, k1 = floor(t * 1.1 + .5) * 3.1 + 50;
    float2 push = out * 7 + w * 9; 
    float n0 = 1 - abs(noise((p + wr - push * f0) / 3.7 + k0, t * .9).x) * 3.4, n1 = 1 - abs(noise((p + wr - push * f1) / 3.7 + k1, t * .9).x) * 3.4;
    float tongue = mix(n0, n1, abs(f0 * 2 - 1)), fine = noise((p - push * f0) / 1.7 + k0, t * 2).x * (1 - abs(f0 * 2 - 1)) + noise((p - push * f1) / 1.7 + k1, t * 2).x * abs(f0 * 2 - 1);
    float d = 1.10 * beat - l + (tongue - .45) * (.30 + .42 * l) + fine * .35;
    float f = smoothstep(.06, .30, d);
    float3 fc = mix(float3(.86, .15, .03), float3(1, .43, .08), smoothstep(.12, .42, d)); fc = mix(fc, float3(1, .74, .28), smoothstep(.40, .78, d)); fc = mix(fc, float3(1, .95, .74), smoothstep(.76, 1.15, d));
    f *= mix(.78, 1.0, smoothstep(.1, .5, d)); c = c * (1 - f) + fc * f; a = a * (1 - f) + f;
  }
  // 火星
  for (int k = 0; k < 9; k++) {
    float2 q = hash2(k + 3.7); float ph = fract(t * (.22 + .20 * q.x) + q.y), id = floor(t * (.22 + .20 * q.x) + q.y); float2 z = hash2(k * 7.1 + id);
    float2 o = w * ph * (34 + 44 * z.x) + n * ((z.y - .5) * 26 * ph + 3 * sin(t * 2.4 + k)); float s = smoothstep(1.25, .25, length(p - o)) * (1 - ph) * live * step(z.x, .30 + heat * .6);
    c = c * (1 - s) + float3(1, .55, .18) * s; a = a * (1 - s) + s;
  }
  return float4(c, saturate(a));
}
"""

final class Camp {
  /// 素材放大的倍数；改它要重跑 素材/camp_assets.py
  static let zoom: CGFloat = 1.6
  static let wood = NSPoint(x: 1160, y: 832), stump = NSPoint(x: 1132, y: 900), fire = NSPoint(x: 1276, y: 868), tent = NSPoint(x: 1398, y: 812)
  static let blaze = NSRect(x: fire.x - 112 * zoom, y: fire.y - 122 * zoom, width: 236 * zoom, height: 232 * zoom)
  static let dir = NSHomeDirectory() + "/Library/Application Support/雪河", todoFile = dir + "/待办.md", noteFile = dir + "/备忘.md"

  private(set) var todos = [String](), done = 0, note = ""
  var ticked = Set<String>()

  static func today() -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f.string(from: Date()) }
  private func lines() -> [String] { (try? String(contentsOfFile: Self.todoFile, encoding: .utf8))?.components(separatedBy: "\n") ?? [] }
  /// “- [ ] 事情”或“- [x] 事情 ✅ 日期”
  private func item(_ l: String) -> (open: Bool, text: String)? {
    guard let r = l.range(of: #"^\s*[-*] \[[ xX]\] "#, options: .regularExpression) else { return nil }
    let t = l[r.upperBound...].trimmingCharacters(in: .whitespaces)
    return t.isEmpty ? nil : (l[r].contains("[ ]"), t)
  }
  func load() {
    let all = lines().compactMap(item)
    todos = all.filter(\.open).map(\.text); done = all.filter { !$0.open && $0.text.hasSuffix("✅ " + Self.today()) }.count
    note = (try? String(contentsOfFile: Self.noteFile, encoding: .utf8)) ?? ""
  }
  private func write(_ l: [String]) {
    try? FileManager.default.createDirectory(atPath: Self.dir, withIntermediateDirectories: true)
    try? l.joined(separator: "\n").write(toFile: Self.todoFile, atomically: true, encoding: .utf8); load()
  }
  func add(_ t: String) {
    var l = lines(); while l.last?.isEmpty == true { l.removeLast() }
    write(l + ["- [ ] " + t, ""])
  }
  func finish(_ t: String) {
    var l = lines()
    guard let i = l.firstIndex(where: { item($0).map { $0.open && $0.text == t } ?? false }), let r = l[i].range(of: "[ ]") else { return }
    l[i].replaceSubrange(r, with: "[x]"); l[i] += " ✅ " + Self.today(); write(l)
  }
  func jot(_ s: String) {
    if s == note { return }
    note = s; try? FileManager.default.createDirectory(atPath: Self.dir, withIntermediateDirectories: true)
    try? s.write(toFile: Self.noteFile, atomically: true, encoding: .utf8)
  }

  // 火：只存什么时候烧完，重启也接得上
  private let d = UserDefaults.standard
  var end: Date { get { Date(timeIntervalSince1970: d.double(forKey: "fireEnd")) } set { d.set(newValue.timeIntervalSince1970, forKey: "fireEnd") } }
  var span: Double { get { max(60, d.double(forKey: "fireSpan")) } set { d.set(newValue, forKey: "fireSpan") } }
  var task: String { get { d.string(forKey: "fireTask") ?? "" } set { d.set(newValue, forKey: "fireTask") } }
  var left: Double { end.timeIntervalSinceNow }
  var burning: Bool { left > 0 }
  var ember: Bool { left <= 0 && left > -300 }
  var heat: CGFloat { burning ? CGFloat(0.25 + 0.75 * min(1, left / span)) : 0 }
  var word: String { burning ? "还剩 \(Int(ceil(left / 60))) 分" : "烧完了，歇一会" }

  /// 今天做完的每一件：从营地往远处多走一段
  private static let trail: [NSPoint] = {
    let p = [(1302, 822), (1322, 748), (1412, 700), (1424, 622), (1352, 556), (1340, 478), (1404, 410), (1462, 350), (1452, 268), (1492, 206)].map { NSPoint(x: $0.0, y: $0.1) }
    var out = [NSPoint](), carry: CGFloat = 0, last = p[0]
    for i in 0..<p.count - 1 { for j in 1...60 {
      let t = CGFloat(j) / 60, a = p[max(0, i - 1)], b = p[i], c = p[i + 1], e = p[min(p.count - 1, i + 2)]
      func cr(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ e: CGFloat) -> CGFloat { 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - e) * t * t + (3 * b - a - 3 * c + e) * t * t * t) }
      let q = NSPoint(x: cr(a.x, b.x, c.x, e.x), y: cr(a.y, b.y, c.y, e.y)); carry += hypot(q.x - last.x, q.y - last.y); last = q
      if carry >= 14.5 { carry = 0; out.append(q) }
    } }
    return out
  }()
  static func draw(logs: Int, done: Int, _ put: (String, NSPoint, CGFloat) -> Void) {
    for i in 0..<max(0, min(done * 5, trail.count - 1)) {
      let p = trail[i], q = trail[i + 1], a = atan2(q.y - p.y, q.x - p.x), s: CGFloat = i % 2 == 0 ? 3.7 : -3.7
      let t = NSAffineTransform(); t.translateX(by: p.x - sin(a) * s, yBy: p.y + cos(a) * s); t.rotate(byRadians: a + (i % 2 == 0 ? 0.12 : -0.12)); t.scale(by: 1.36)
      NSGraphicsContext.saveGraphicsState(); t.concat()
      NSColor(white: 1, alpha: 0.75).setFill(); NSBezierPath(ovalIn: NSRect(x: -3.1, y: -1.9, width: 6.6, height: 4.4)).fill()
      NSColor(srgbRed: 0.40, green: 0.49, blue: 0.66, alpha: 0.85).setFill(); NSBezierPath(ovalIn: NSRect(x: -3.0, y: -1.7, width: 6.0, height: 3.3)).fill()
      NSColor(srgbRed: 0.25, green: 0.33, blue: 0.50, alpha: 0.55).setFill(); NSBezierPath(ovalIn: NSRect(x: -0.4, y: -1.5, width: 3.2, height: 2.3)).fill()
      NSGraphicsContext.restoreGraphicsState()
    }
    put("帐篷", tent, 96 * zoom); put("火塘", fire, 48 * zoom); put("木墩", stump, 44 * zoom)
    for k in 0..<min(logs, 9) {
      let up = k > 4, off = (CGFloat(up ? k - 5 : k) - 2) * 5.6 * zoom + (up ? 2.8 * zoom : 0)
      put("柴\(k % 3)", NSPoint(x: wood.x - off * 0.24 + CGFloat(k % 2) * 2, y: wood.y + off - (up ? 3 * zoom : 0)), 40 * zoom)
    }
  }
}

// MARK: 三块玻璃上的字

private func pale(_ r: NSRect, _ s: String, on: Bool = false) {
  NSColor(white: 1, alpha: 0.42).setFill(); NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill()
  NSColor(srgbRed: 0.36, green: 0.46, blue: 0.60, alpha: 0.30).setStroke()
  let p = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: r.height / 2, yRadius: r.height / 2); p.lineWidth = 1; p.stroke()
  let t = text(s, song(14.5), ink, line: 20); t.draw(at: NSPoint(x: r.midX - ceil(t.size().width) / 2, y: r.midY - 10))
}
private func flame(_ c: NSPoint, _ on: Bool) {
  let p = NSBezierPath()
  p.move(to: NSPoint(x: c.x + 0.6, y: c.y - 8))
  p.curve(to: NSPoint(x: c.x + 5.2, y: c.y + 2.4), controlPoint1: NSPoint(x: c.x + 1.2, y: c.y - 4.2), controlPoint2: NSPoint(x: c.x + 5.2, y: c.y - 2.4))
  p.curve(to: NSPoint(x: c.x, y: c.y + 7.4), controlPoint1: NSPoint(x: c.x + 5.2, y: c.y + 5.4), controlPoint2: NSPoint(x: c.x + 3, y: c.y + 7.4))
  p.curve(to: NSPoint(x: c.x - 5.2, y: c.y + 2.2), controlPoint1: NSPoint(x: c.x - 3, y: c.y + 7.4), controlPoint2: NSPoint(x: c.x - 5.2, y: c.y + 5.2))
  p.curve(to: NSPoint(x: c.x - 2.4, y: c.y - 2.6), controlPoint1: NSPoint(x: c.x - 5.2, y: c.y - 0.2), controlPoint2: NSPoint(x: c.x - 3.4, y: c.y - 1.2))
  p.curve(to: NSPoint(x: c.x + 0.6, y: c.y - 8), controlPoint1: NSPoint(x: c.x - 0.6, y: c.y - 3.6), controlPoint2: NSPoint(x: c.x + 0.8, y: c.y - 5.4))
  p.close(); p.lineWidth = 1.3
  if on { red.setFill(); p.fill() } else { soft.withAlphaComponent(0.75).setStroke(); p.stroke() }
}
private let cut: NSString.DrawingOptions = [.usesLineFragmentOrigin, .truncatesLastVisibleLine]

extension App {
  func sheet(_ id: String) -> Sheet {
    let base: CGFloat = 742
    switch id {
    case "todo":
      let w: CGFloat = 384, all = camp.todos, n = min(8, all.count), more = all.count - n, gap: CGFloat = 34
      let foot = 60 + gap * CGFloat(max(1, n)) + (more > 0 ? 24 : 0) + 14, h = foot + 52, p = NSRect(x: 1070, y: base - h, width: w, height: h)
      var spots = [(NSRect, String, () -> Void)]()
      for i in 0..<n {
        let t = all[i], y = p.minY + 60 + gap * CGFloat(i)
        spots.append((NSRect(x: p.minX + 16, y: y, width: w - 80, height: gap), "做完：" + t, { [weak self] in self?.tick(t) }))
        spots.append((NSRect(x: p.maxX - 56, y: y, width: 44, height: gap), "点火：" + t, { [weak self] in self?.camp.task = t; self?.show("fire") }))
      }
      return Sheet(panel: p, btn: NSRect(x: p.maxX - 26 - 64, y: p.minY + 17, width: 64, height: 32), label: "收起", room: NSRect(x: p.minX, y: base - 60 - gap * 8 - 90, width: w, height: 60 + gap * 8 + 90), spots: spots) { [camp] in
        text("待办", song(19, bold: true), ink, line: 27).draw(at: NSPoint(x: 26, y: 18))
        if camp.done > 0 { text("今天做完 \(camp.done) 件", song(13), soft, line: 18).draw(at: NSPoint(x: 76, y: 25)) }
        if n == 0 { text("柴堆空了，写一件事添一根", song(15), soft, line: 22).draw(at: NSPoint(x: 26, y: 66)) }
        for i in 0..<n {
          let t = all[i], y = 60 + gap * CGFloat(i), off = camp.ticked.contains(t), hot = camp.burning && camp.task == t
          let o = NSBezierPath(ovalIn: NSRect(x: 27, y: y + 9, width: 16, height: 16)); o.lineWidth = 1.4
          if off {
            NSColor(srgbRed: 0.22, green: 0.35, blue: 0.54, alpha: 1).setFill(); o.fill(); NSColor.white.setStroke()
            let v = NSBezierPath(); v.move(to: NSPoint(x: 31, y: y + 17.2)); v.line(to: NSPoint(x: 34, y: y + 20.4)); v.line(to: NSPoint(x: 39.4, y: y + 13.8)); v.lineWidth = 1.7; v.lineCapStyle = .round; v.lineJoinStyle = .round; v.stroke()
          } else { soft.withAlphaComponent(0.8).setStroke(); o.stroke() }
          let s = NSMutableAttributedString(attributedString: text(t, song(15.5), off ? soft : ink, line: 22))
          if off { s.addAttribute(.strikethroughStyle, value: 1, range: NSRange(location: 0, length: s.length)) }
          s.draw(with: NSRect(x: 54, y: y + 6, width: w - 54 - 62, height: 24), options: cut)
          flame(NSPoint(x: w - 34, y: y + 17), hot)
        }
        if more > 0 { text("还有 \(more) 件", song(13), soft, line: 18).draw(at: NSPoint(x: 54, y: 60 + gap * CGFloat(n) + 2)) }
        NSColor(srgbRed: 0.30, green: 0.38, blue: 0.50, alpha: 0.45).setFill(); NSRect(x: 26, y: h - 22, width: w - 52, height: 1).fill()
      }
    case "memo":
      let p = NSRect(x: 1084, y: base - 330, width: 400, height: 330)
      return Sheet(panel: p, btn: NSRect(x: p.maxX - 26 - 64, y: p.minY + 17, width: 64, height: 32), label: "收起") {
        text("备忘", song(19, bold: true), ink, line: 27).draw(at: NSPoint(x: 26, y: 18))
      }
    default:
      let lit = camp.burning || camp.ember, name = camp.task, w: CGFloat = 348, h: CGFloat = lit ? 172 : 142, p = NSRect(x: 1122, y: base - h, width: w, height: h)
      func title(_ s: String) { text(s, song(17, bold: true), ink, line: 25).draw(with: NSRect(x: 26, y: 19, width: w - 52, height: 25), options: cut) }
      if !lit {
        let bw: CGFloat = 92, xs = [0, 1, 2].map { 26 + CGFloat($0) * (bw + 10) }, m = [15, 25, 50]
        return Sheet(panel: p, room: NSRect(x: p.minX, y: base - 172, width: w, height: 172),
          spots: zip(xs, m).map { x, m in (NSRect(x: p.minX + x, y: p.minY + 80, width: bw, height: 38), "专注 \(m) 分钟", { [weak self] in self?.ignite(m) }) }) {
          title(name.isEmpty ? "生火，专注一会" : name)
          text(name.isEmpty ? "火灭了就是时间到" : "烧这根柴，火灭了就是时间到", song(13), soft, line: 18).draw(at: NSPoint(x: 26, y: 49))
          for (x, m) in zip(xs, m) { pale(NSRect(x: x, y: 80, width: bw, height: 38), "\(m) 分") }
        }
      }
      let out = camp.ember, side = NSRect(x: p.minX + 26, y: p.maxY - 52, width: 104, height: 32)
      return Sheet(panel: p, btn: NSRect(x: p.maxX - 26 - 84, y: p.maxY - 52, width: 84, height: 32), label: out ? (name.isEmpty ? "好" : "做完了") : "灭火",
        spots: [(side, out ? "再烧一轮" : "再添 5 分", { [weak self] in guard let self else { return }; out ? ignite(Int(camp.span / 60)) : stoke() })]) { [camp] in
        title(name.isEmpty ? "专注" : name)
        if out { text("\(Int(camp.span / 60)) 分烧完了", song(28), ink, line: 38).draw(at: NSPoint(x: 26, y: 56)) } else {
          text("\(Int(ceil(camp.left / 60)))", song(38), ink, line: 46).draw(at: NSPoint(x: 26, y: 52))
          let nw = ceil(text("\(Int(ceil(camp.left / 60)))", song(38), ink, line: 46).size().width)
          text("分", song(16), ink, line: 22).draw(at: NSPoint(x: 32 + nw, y: 66))
          let f = DateFormatter(); f.dateFormat = "HH:mm"; let e = text("烧到 " + f.string(from: camp.end), song(13), soft, line: 18)
          e.draw(at: NSPoint(x: w - 26 - ceil(e.size().width), y: 69))
        }
        pale(NSRect(x: 26, y: h - 52, width: 104, height: 32), out ? "再烧一轮" : "再添 5 分")
      }
    }
  }

  func campGlass(_ id: String) -> Glass {
    let n = camp.todos.count, s = sheet(id)
    switch id {
    case "todo": return Glass(Stop(id: id, title: n == 0 ? "柴堆空了" : "\(n) 件待办"), source: Camp.wood, seedR: 9, anchor: NSPoint(x: 1204, y: 752), right: true, lamp: false, sheet: s)
    case "memo":
      let l = camp.note.components(separatedBy: "\n").first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
      return Glass(Stop(id: id, title: l ?? "备忘"), source: Camp.tent, seedR: 12, anchor: NSPoint(x: 1478, y: 706), right: true, lamp: false, sheet: s)
    default:
      let lit = camp.burning || camp.ember
      return Glass(Stop(id: "fire", title: lit ? camp.word : "生火，专注一会"), source: Camp.fire, seedR: 12, anchor: NSPoint(x: 1212, y: 914), right: false, lamp: false, sheet: s)
    }
  }

  /// 营地三处：指上去冒出名字，点开是详情，再点收回
  func pitch() {
    for (id, name, r) in [("todo", "待办", NSRect(x: 1112, y: 796, width: 80, height: 124)), ("fire", "番茄钟", NSRect(x: 1242, y: 834, width: 68, height: 68)), ("memo", "备忘", NSRect(x: 1334, y: 760, width: 130, height: 104))] {
      stones.append(hit(r, name, up: 3, act: { [weak self] _ in
        guard let self else { return }
        if let s = slab(id), s.glass.isOpen { fold(s) } else { show(id) }
      }, over: { [weak self] on in
        guard let self else { return }
        onCamp = on ? id : nil
        if !on { settle(); return }
        if slab(id) != nil || tent?.glass.isOpen == true { return }
        drop(&tent); tent = pour(campGlass(id))
      }))
    }
  }
  func slab(_ id: String) -> Slab? { id == "fire" && clock != nil ? clock : tent?.glass.stop.id == id ? tent : nil }
  func show(_ id: String) {
    if let t = tent, t.glass.stop.id != id { drop(&tent) }
    if id == "fire", let c = clock { if !c.glass.isOpen { c.glass.refit(sheet("fire")); toggle(c) }; return }
    if tent == nil { tent = pour(campGlass(id)) }
    guard let t = tent, !t.glass.isOpen else { return }
    t.glass.refit(sheet(id)); toggle(t)
    if id != "fire" { edit(t) }
  }
  func fold(_ s: Slab) { shut(s); if s.glass.isOpen { toggle(s) }; settle() }
  /// 收走输入框；待办写了没按回车的，也放上柴堆
  func shut(_ s: Slab) {
    guard let f = s.field else { return }
    s.field = nil
    if let t = f.contentView as? NSTextField, t.identifier?.rawValue == "todo" {
      let w = t.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      if !w.isEmpty { camp.add(w); DispatchQueue.main.async { [weak self] in self?.kindle() } }
    }
    f.close()
  }
  func settle() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
      guard let self, let g = tent?.glass, !g.isOpen, !g.over, onCamp != g.stop.id else { return }
      drop(&tent)
    }
  }
  func repaint(_ s: Slab?) {
    guard let s else { return }
    s.glass.refit(sheet(s.glass.stop.id)); aim(s); s.view.wake()
  }

  /// 输入框一点开就接键盘，字等玻璃淌开了再显出来
  func edit(_ s: Slab) {
    DispatchQueue.main.async { [weak self, weak s] in
      guard let self, let s, s.glass.isOpen, s.field == nil, !s.glass.leaving else { return }
      let (k, _, _) = RiverView.fit(art?.frame.size ?? .zero), p = s.glass.panel, memo = s.glass.stop.id == "memo"
      let r = global(memo ? NSRect(x: p.minX + 21, y: p.minY + 58, width: p.width - 42, height: p.height - 78) : NSRect(x: p.minX + 24, y: p.maxY - 52, width: p.width - 48, height: 28))
      let v: NSView, first: NSView
      if memo {
        let scroll = NSScrollView(frame: NSRect(origin: .zero, size: r.size)), t = NSTextView(frame: scroll.bounds)
        scroll.drawsBackground = false; scroll.hasVerticalScroller = true; scroll.scrollerStyle = .overlay; scroll.autohidesScrollers = true; scroll.borderType = .noBorder
        t.drawsBackground = false; t.isRichText = false; t.allowsUndo = true; t.autoresizingMask = .width; t.isVerticallyResizable = true
        let ps = NSMutableParagraphStyle(); ps.minimumLineHeight = 25 * k; ps.maximumLineHeight = 25 * k
        t.defaultParagraphStyle = ps; t.typingAttributes = [.font: song(15.5 * k), .foregroundColor: ink, .paragraphStyle: ps]
        t.textStorage?.setAttributedString(NSAttributedString(string: camp.note, attributes: t.typingAttributes)); t.insertionPointColor = red
        t.isAutomaticQuoteSubstitutionEnabled = false; t.isAutomaticDashSubstitutionEnabled = false
        t.delegate = self; scroll.documentView = t; v = scroll; first = t
      } else {
        let t = Self.line(r.size, "再添一件，回车放上柴堆", k); t.delegate = self; t.identifier = .init("todo"); v = t; first = t
      }
      v.appearance = NSAppearance(named: .aqua)
      let f = Panel(r, v, up: 6, mouse: true); f.typing = true; f.alphaValue = 0; s.field = f
      f.makeKeyAndOrderFront(nil); f.makeFirstResponder(first)
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { NSAnimationContext.runAnimationGroup { $0.duration = 0.2; f.animator().alphaValue = 1 } }
    }
  }
  static func line(_ size: NSSize, _ hint: String, _ k: CGFloat) -> NSTextField {
    let b = NSTextField(frame: NSRect(origin: .zero, size: size)); b.font = song(16 * k); b.textColor = ink
    b.isBordered = false; b.drawsBackground = false; b.focusRingType = .none; b.usesSingleLineMode = true; b.cell?.isScrollable = true
    b.placeholderAttributedString = NSAttributedString(string: hint, attributes: [.font: song(16 * k), .foregroundColor: soft.withAlphaComponent(0.7)])
    return b
  }
  func textDidChange(_ n: Notification) { if let t = n.object as? NSTextView { camp.jot(t.string); water?.note = !camp.note.isEmpty } }
  func textView(_ t: NSTextView, doCommandBy s: Selector) -> Bool {
    if s == #selector(NSResponder.cancelOperation(_:)) { tent.map(fold); return true }
    return false
  }

  /// 划掉一件：留一口气的时间反悔，再点一下就撤回
  func tick(_ t: String) {
    if camp.ticked.remove(t) == nil {
      camp.ticked.insert(t)
      DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
        guard let self, camp.ticked.remove(t) != nil else { return }
        camp.finish(t); if camp.task == t, !camp.burning { camp.task = "" }
        kindle()
      }
    }
    repaint(tent)
  }

  func ignite(_ m: Int) {
    camp.span = Double(m) * 60; camp.end = Date().addingTimeInterval(camp.span)
    if tent?.glass.stop.id == "fire" { drop(&tent) }
    drop(&clock); kindle()
  }
  func stoke() { camp.end = camp.end.addingTimeInterval(300); camp.span += 300; kindle() }
  /// 主按钮：灭火，或者烧完后说“做完了”
  func douse() {
    if camp.ember, !camp.task.isEmpty { camp.finish(camp.task) }
    camp.end = Date(timeIntervalSince1970: 0); camp.task = ""; kindle()
  }

  /// 营地跟着数据走：柴的根数、脚印、火势、玻璃上的数
  func kindle() {
    guard art != nil else { return }
    let lit = camp.burning || camp.ember
    if river.logs != camp.todos.count || river.steps != camp.done { river.logs = camp.todos.count; river.steps = camp.done; river.needsDisplay = true; paper() }
    if let w = water { w.heat = camp.heat; w.ember = camp.ember ? 1 : 0; w.note = !camp.note.isEmpty; w.pace() }
    if !lit { drop(&clock) } else if clock == nil { clock = pour(campGlass("fire")) }
    // 字没变就不重画
    let now = "\(camp.todos)\(camp.done)\(camp.task)\(camp.ember)\(lit ? camp.word : "")\(camp.end)"
    if now != said {
      said = now
      if let c = clock { c.glass.rename(camp.word); repaint(c) }
      if let t = tent, t.glass.stop.id != "memo" { repaint(t) }
    }
    // 备忘文件被别处改了，而你没在打字：跟上
    if let f = tent?.field, !f.isKeyWindow, let v = (f.contentView as? NSScrollView)?.documentView as? NSTextView, v.string != camp.note { v.string = camp.note }
    bell?.invalidate(); bell = nil
    if lit {
      let next = camp.burning ? camp.left : camp.left + 300
      bell = Timer.scheduledTimer(withTimeInterval: max(0.2, next + 0.1), repeats: false) { [weak self] _ in
        guard let self else { return }
        if camp.ember, camp.left > -60 { NSSound(named: "Glass")?.play() }
        kindle()
      }
    }
  }
}
