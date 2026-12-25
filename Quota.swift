import AppKit

// 订阅额度：雪地上三个小雪堆，Claude、GPT、反重力。用掉就化，翻新就重新堆满；点开是一张小卡片。
// Claude 和反重力：桌面自己定时问两家的官方命令行，登录单独存放（见 Asker）。
// GPT：读 magpie（可选的本机模型路由）查完额度记下的 quotas.json，没装就是个淡影。

struct Meter: Equatable {
  var who = "", group = "", name = "", used = 0.0, reset: Date?
  var rest: Int { Int(max(0, 100 - used).rounded()) }
  /// 过了翻新的钟点，旧数就不作数了
  var known: Bool { reset.map { $0 > Date() } ?? true }
}

struct Plan: Equatable {
  var id = "", name = "", tag = "", time: Date?, meters = [Meter](), hint = "", linked = true
  /// 雪堆只看一个数。一个账号看它最紧的那条；几个账号轮着用，看最宽裕的那个
  var top: Meter? {
    Dictionary(grouping: meters.filter(\.known), by: \.who).values.compactMap { $0.max { $0.used < $1.used } }.min { $0.used < $1.used }
  }
  /// 化了几档：5 是满的，0 是露出地面；没登录过就没有
  var level: Int? { time == nil ? nil : top.map { Int((Double($0.rest) / 20).rounded()) } ?? 5 }
  var word: String { name + " " + (time == nil ? "还没登录" : top.map { "还剩 \($0.rest)%" } ?? "已翻新") }
  var live: Bool { time.map { Date().timeIntervalSince($0) < 3600 } ?? false }
}

extension Source {
  func plans() -> [Plan] {
    let iso = ISO8601DateFormatter(), frac = ISO8601DateFormatter(); frac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    func date(_ v: Any?) -> Date? { (v as? String).flatMap { iso.date(from: $0) ?? frac.date(from: $0) ?? iso.date(from: $0.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)) } }
    func num(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
    func json(_ p: String) -> [String: Any] { fm.contents(atPath: home + p).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:] }

    let names = ["prolite": "Pro Lite", "plus": "Plus", "pro": "Pro", "max": "Max", "team": "Team", "free": "Free"]
    let all = json("/.config/magpie/quotas.json")
    /// 一家的账号，一天内查到过的才算
    func read(_ p: String) -> [(tag: String, time: Date, windows: [[String: Any]])] {
      all.filter { $0.key.hasPrefix(p + "/") }.compactMap { _, v in
        guard let v = v as? [String: Any], let t = date(v["at"]), Date().timeIntervalSince(t) < 86400,
          let q = v["quota"] as? [String: Any], let w = q["windows"] as? [[String: Any]], !w.isEmpty else { return nil }
        let tag = q["plan"] as? String ?? ""
        return (names[tag.lowercased()] ?? tag, t, w)
      }.sorted { ($0.tag, $1.time) < ($1.tag, $0.time) }
    }
    let span = ["5 hours": "5 小时", "7 days": "7 天"]

    var claude = Plan(id: "claude", name: "Claude", hint: "还没有记录")
    let own = (json("/Library/Application Support/Claude/plan-usage-history.json")["samples"] as? [[String: Any]])?.max { num($0["t"]) < num($1["t"]) }
    if let own, let u = own["u"] as? [String: Any] {
      let t = Date(timeIntervalSince1970: num(own["t"]) / 1000)
      claude.time = t; claude.meters = [Meter(name: "5 小时", used: num(u["fh"]), reset: t.addingTimeInterval(5 * 3600)), Meter(name: "7 天", used: num(u["sd"]), reset: t.addingTimeInterval(7 * 86400))]
      // 这份记录没写翻新的钟点，上面只是最晚的那一刻，不拿来显示
    }
    // 官方命令行：Current week (all models): 28% used · resets Dec 28, 7am (Asia/Shanghai)
    claude.linked = Asker.linked("claude")
    if let (t, raw) = Asker.answer("claude"), t > claude.time ?? .distantPast {
      let said = ((try? JSONSerialization.jsonObject(with: raw)) as? [String: Any])?["result"] as? String ?? ""
      let m = said.components(separatedBy: "\n").compactMap { Asker.line($0, t) }
      if !m.isEmpty { claude.time = t; claude.meters = m }
    }

    var gpt = Plan(id: "gpt", name: "GPT", hint: "在 magpie 里登录 ChatGPT")
    let mine = read("codex")
    gpt.time = mine.map(\.time).max()
    for (i, a) in mine.enumerated() {
      gpt.meters += a.windows.compactMap { w in
        (w["name"] as? String).map { Meter(who: "\(i)", group: mine.count > 1 ? a.tag : "", name: span[$0] ?? $0, used: num(w["used"]), reset: date(w["resetsAt"])) }
      }
    }
    if mine.count == 1 { gpt.tag = mine[0].tag }

    var agy = Plan(id: "agy", name: "反重力", hint: "登录一次，这里就会有数", linked: Asker.linked("agy"))
    if let (t, raw) = Asker.answer("agy") { agy.meters = Asker.pools(raw); if !agy.meters.isEmpty { agy.time = t } }
    return [claude, gpt, agy]
  }
}

/// 问官方命令行要额度。每家一个单独的配置夹，里面有 ok 才算登录过；回答原样存着，画的时候再读
enum Asker {
  static let root = NSHomeDirectory() + "/Library/Application Support/雪河/"
  static var tried = [String: Date](), busy = Set<String>()
  static func linked(_ id: String) -> Bool { FileManager.default.fileExists(atPath: root + id + "/ok") }
  static func answer(_ id: String) -> (Date, Data)? {
    let p = root + id + "/额度.json"
    guard linked(id), let d = FileManager.default.contents(atPath: p), let t = (try? FileManager.default.attributesOfItem(atPath: p))?[.modificationDate] as? Date else { return nil }
    return (t, d)
  }

  /// 在主线程上叫；gap 秒内问过就不再问
  static func ask(_ gap: TimeInterval, _ done: @escaping () -> Void) {
    for (id, tool, args) in [("claude", "claude", ["-p", "/usage", "--output-format", "json", "--no-session-persistence", "--strict-mcp-config", "--setting-sources", ""]), ("agy", "agy", ["usage", "--json"])] {
      let last = max(tried[id] ?? .distantPast, answer(id)?.0 ?? .distantPast), home = NSHomeDirectory(), dir = root + id
      guard linked(id), !busy.contains(id), Date().timeIntervalSince(last) > gap,
        let bin = [home + "/.local/bin/", "/opt/homebrew/bin/", "/usr/local/bin/"].map({ $0 + tool }).first(where: FileManager.default.isExecutableFile) else { continue }
      tried[id] = Date(); busy.insert(id)
      DispatchQueue.global(qos: .utility).async {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: bin); p.arguments = args; p.currentDirectoryURL = URL(fileURLWithPath: dir)
        // 只给它最少的环境，免得被别处的设置带去走中转
        p.environment = ["PATH": "/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin", "USER": NSUserName(), "LANG": "en_US.UTF-8", "TMPDIR": NSTemporaryDirectory(), "HOME": id == "agy" ? dir : home]
          .merging(id == "agy" ? ["AGY_CLI_FORCE_FILE_TOKEN_STORAGE": "1", "AGY_CLI_DISABLE_AUTO_UPDATE": "1"] : ["CLAUDE_CONFIG_DIR": dir, "DISABLE_AUTOUPDATER": "1"]) { $1 }
        p.standardInput = FileHandle.nullDevice; p.standardOutput = out; p.standardError = FileHandle.nullDevice
        if (try? p.run()) != nil {
          DispatchQueue.global().asyncAfter(deadline: .now() + 45) { if p.isRunning { p.terminate() } }
          let d = out.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
          if p.terminationStatus == 0, let s = String(data: d, encoding: .utf8), id == "agy" ? (try? JSONSerialization.jsonObject(with: d)) != nil : s.contains("% used") { try? d.write(to: URL(fileURLWithPath: dir + "/额度.json"), options: .atomic) }
        }
        DispatchQueue.main.async { busy.remove(id); done() }
      }
    }
  }

  static func line(_ l: String, _ now: Date) -> Meter? {
    guard let m = l.firstMatch(of: #/^Current (session|week)(?: \(([^)]*)\))?: (\d+)% used(?: · resets (.+?)(?: \(.*\))?)?$/#) else { return nil }
    let who = m.2.map(String.init) ?? ""
    return Meter(name: m.1 == "session" ? "5 小时" : who == "all models" ? "7 天" : "7 天 " + who.replacingOccurrences(of: " only", with: ""), used: Double(m.3)!, reset: m.4.flatMap { due(String($0), now) })
  }
  /// Dec 28 at 7am / Dec 25, 3:30pm / Jan 1, 2027 at 7am
  static func due(_ said: String, _ now: Date) -> Date? {
    let s = said.replacingOccurrences(of: " at ", with: ", ")
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.amSymbol = "am"; f.pmSymbol = "pm"
    let y = Calendar.current.component(.year, from: now)
    for (t, k) in [(s, "MMM d, yyyy, h:mma"), (s, "MMM d, yyyy, ha"), ("\(y) " + s, "yyyy MMM d, h:mma"), ("\(y) " + s, "yyyy MMM d, ha")] { f.dateFormat = k; if let d = f.date(from: t) { return d } }
    return nil
  }

  /// 反重力：command.data.groups 每组一池模型，buckets 里是 weekly 和 5h，写的是还剩多少
  static func pools(_ raw: Data) -> [Meter] {
    let j = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any], iso = ISO8601DateFormatter()
    let groups = ((j?["command"] as? [String: Any])?["data"] as? [String: Any])?["groups"] as? [[String: Any]] ?? []
    return groups.flatMap { g -> [Meter] in
      let who = (g["name"] as? String ?? "").replacingOccurrences(of: #"(?i) models$"#, with: "", options: .regularExpression).replacingOccurrences(of: " and ", with: "/")
      return (g["buckets"] as? [[String: Any]] ?? []).map { b in
        let w = b["window"] as? String ?? "", reset = (b["reset_time"] as? String).flatMap(iso.date)
        // 用光时“剩余”这一项可能整个省掉
        let rest = (b["remaining_fraction"] as? NSNumber)?.doubleValue ?? (reset == nil ? 1 : 0)
        return Meter(group: who, name: w == "weekly" ? "7 天" : w == "5h" ? "5 小时" : w, used: (1 - rest) * 100, reset: reset)
      }.sorted { $0.name < $1.name }
    }
  }
}

private let deep = NSColor(srgbRed: 0.22, green: 0.35, blue: 0.54, alpha: 1)
private func clock(_ d: Date) -> String {
  let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN"); let c = Calendar.current
  f.dateFormat = c.isDateInToday(d) ? "HH:mm" : c.isDateInTomorrow(d) ? "明天 HH:mm" : "EEE HH:mm"
  return f.string(from: d)
}
private func flush(_ t: NSAttributedString, _ x: CGFloat, _ y: CGFloat) { t.draw(at: NSPoint(x: x - ceil(t.size().width), y: y)) }

/// 一个雪堆：在哪、化到第几档
struct Heap: Equatable { var at = NSPoint.zero, level: Int? }

extension Glass {
  /// 从雪堆里冒出来的一粒玻璃，点一下摊成这一家的小卡片。span 是三个雪堆从上到下占的一段，玻璃要让开；view 是屏幕看得见的范围
  static func heap(_ i: Int, _ q: Plan, at c: NSPoint, span: ClosedRange<CGFloat>, in view: NSRect, _ link: @escaping (String) -> Void) -> Glass {
    let s = Stop(id: "heap\(i)", title: q.word), room = view.insetBy(dx: 16, dy: 16)
    func fit(_ w: CGFloat, _ h: CGFloat) -> NSRect {
      NSRect(x: max(room.minX, min(room.maxX - w, c.x - w / 2)), y: span.upperBound + 22 + h > room.maxY ? span.lowerBound - 22 - h : span.upperBound + 22, width: w, height: h)
    }
    let pill = fit(ceil(text(s.title, song(15), ink, line: 21).size().width) + 40, 38)
    let g = Glass(s, source: c, seedR: 8, anchor: pill.origin, right: false, lamp: false, sheet: card(q, link, fit))
    g.mid = true; g.fog = 0.17; return g
  }

  private static func card(_ q: Plan, _ link: @escaping (String) -> Void, _ fit: (CGFloat, CGFloat) -> NSRect) -> Sheet {
    let w: CGFloat = 236, x: CGFloat = 22, groups = q.meters.map(\.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
    let titled = groups != [""], again = q.id != "gpt" && !q.live
    let foot = q.meters.isEmpty ? q.hint : q.live ? "" : (q.time.map { let t = when($0); return t.contains("月") ? t : t + " 的数" } ?? "")
    let tall = 50 + CGFloat(q.meters.count) * 32 + (titled ? CGFloat(groups.count) * 24 : 0) + (foot.isEmpty ? 0 : 28) + 8
    let own = q.id == "claude" && Asker.answer("claude")?.0 != q.time, p = fit(w, tall)
    var s = Sheet(panel: p) {
      let head = text(q.name, song(17, bold: true), ink, line: 25); head.draw(at: NSPoint(x: x, y: 14))
      if !q.tag.isEmpty { text(q.tag, song(13), soft, line: 18).draw(at: NSPoint(x: x + ceil(head.size().width) + 8, y: 19)) }
      if !q.meters.isEmpty { flush(text("翻新", song(12.5), soft, line: 18), w - x - 50, 20); flush(text("还剩", song(12.5), soft, line: 18), w - x, 20) }
      var y: CGFloat = 50
      for g in groups {
        if titled { text(g, song(13), soft, line: 18).draw(at: NSPoint(x: x, y: y)); y += 24 }
        for m in q.meters where m.group == g {
          let low = m.known && m.rest <= 20
          text(m.name, song(14.5), ink, line: 20).draw(at: NSPoint(x: x, y: y - 2))
          flush(text(m.known ? "\(m.rest)%" : "100%", song(14.5, bold: true), low ? red : ink, line: 20), w - x, y - 2)
          if !m.known { flush(text("刚翻新", song(13), soft, line: 18), w - x - 50, y - 1) } else if !own, let r = m.reset { flush(text(clock(r), song(13), soft, line: 18), w - x - 50, y - 1) }
          let line = NSRect(x: x, y: y + 21, width: w - x * 2, height: 2.5)
          NSColor(srgbRed: 0.36, green: 0.46, blue: 0.60, alpha: 0.24).setFill(); NSBezierPath(roundedRect: line, xRadius: 1.25, yRadius: 1.25).fill()
          if m.rest > 0 { var f = line; f.size.width = max(2.5, line.width * (m.known ? CGFloat(m.rest) / 100 : 1)); (low ? red : deep).withAlphaComponent(q.live ? 0.9 : 0.45).setFill(); NSBezierPath(roundedRect: f, xRadius: 1.25, yRadius: 1.25).fill() }
          y += 32
        }
      }
      if !foot.isEmpty {
        text(foot, song(13), soft, line: 18).draw(at: NSPoint(x: x, y: y))
        if again { flush(text(q.linked ? "重新登录 ›" : "去登录 ›", song(13, bold: true), ink, line: 18), w - x, y) }
      }
    }
    if again { s.spots = [(NSRect(x: p.maxX - x - 78, y: p.maxY - 42, width: 84, height: 30), "登录" + q.name, { link(q.id) })] }
    return s
  }
}

extension App {
  /// 三个雪堆松松地挨着，一起搬
  static let nest = [NSPoint(x: -44, y: 6), NSPoint(x: 1, y: -9), NSPoint(x: 43, y: 11)]
  static let home = NSPoint(x: 1052, y: 128)
  /// 屏幕看得见的那一块壁纸
  var seen: NSRect {
    let f = art?.frame.size ?? NSSize(width: 1512, height: 982), (k, dx, dy) = RiverView.fit(f)
    return NSRect(x: -dx / k, y: -dy / k, width: f.width / k, height: f.height / k)
  }
  func keep(_ p: NSPoint) -> NSPoint { NSPoint(x: max(seen.minX + 68, min(seen.maxX - 68, p.x)), y: max(seen.minY + 62, min(seen.maxY - 40, p.y))) }
  var nestAt: NSPoint {
    let v = UserDefaults.standard.array(forKey: "nest") as? [Double] ?? []
    return keep(v.count == 2 ? NSPoint(x: v[0], y: v[1]) : Self.home)
  }
  private func rect(_ i: Int) -> NSRect { let p = river.heaps[i].at; return NSRect(x: p.x - 17, y: p.y - 17, width: 34, height: 34) }

  private func lay(_ o: NSPoint) {
    let new = plans.indices.prefix(3).map { Heap(at: NSPoint(x: o.x + Self.nest[$0].x, y: o.y + Self.nest[$0].y), level: plans[$0].level) }
    if new == river.heaps { return }
    river.smear(); river.heaps = new; river.smear()
    if mounds.count != new.count {
      mounds.forEach { $0.close() }
      mounds = new.indices.map { i in
        hit(rect(i), plans[i].name + "额度", up: 3, act: { [weak self] n in if n == 1 { self?.press(i) } }, over: { [weak self] on in
          guard let self, grab == nil else { return }
          river.smear(); onHeap = on ? i : nil; river.onHeap = onHeap; river.smear()
          if !on { ebb(); return }
          if let g = heap?.glass, g.isOpen || g.stop.id == "heap\(i)" { return }
          drop(&heap); heap = pour(mound(i))
        }, drag: { [weak self] d, end in self?.haul(d, end) })
      }
    } else { for i in new.indices { mounds[i].setFrame(global(rect(i)), display: false) } }
  }

  func mound(_ i: Int) -> Glass {
    .heap(i, plans[i], at: river.heaps[i].at, span: river.heaps.map(\.at.y).min()!...river.heaps.map(\.at.y).max()!, in: seen) { id in _ = NSWorkspace.shared.open(Bundle.main.resourceURL!.appendingPathComponent(id == "agy" ? "接反重力.command" : "接Claude.command")) }
  }
  func press(_ i: Int) {
    guard river.heaps.indices.contains(i) else { return }
    if heap?.glass.stop.id != "heap\(i)" { drop(&heap); heap = pour(mound(i)) }
    heap.map(toggle)
  }

  /// 按住拖：三个雪堆和摊开的卡片一起走，松手记住。d 是离按下处多远（屏幕点）
  func haul(_ d: NSPoint, _ end: Bool) {
    if grab == nil { grab = nestAt; if heap?.glass.isOpen == false { drop(&heap) } }
    let k = RiverView.fit(art?.frame.size ?? .zero).k, old = river.heaps.first?.at ?? .zero
    let to = keep(NSPoint(x: grab!.x + d.x / k, y: grab!.y - d.y / k)); lay(to)
    if let s = heap, let now = river.heaps.first?.at {
      let by = NSPoint(x: now.x - old.x, y: now.y - old.y)
      s.glass.shift(by)
      for w in s.hits + [s.panel] { w.setFrameOrigin(NSPoint(x: w.frame.minX + by.x * k, y: w.frame.minY - by.y * k)) }
      s.view.wake()
    }
    guard end else { return }
    grab = nil; UserDefaults.standard.set([Double(to.x), Double(to.y)], forKey: "nest"); paper()
    // 卡片拖到边上露不全，就换到雪堆的另一侧
    if let s = heap, !seen.contains(s.glass.panel) { swap(&heap, mound(Int(s.glass.stop.id.suffix(1))!)) }
    heap?.view.wake()
  }

  /// 数变了：雪堆化一点或长一点，摊开着的卡片原地换字
  func gauge() {
    guard art != nil, !plans.isEmpty, grab == nil else { return }
    // 桌面看得见才问，十分钟一次
    if art?.occlusionState.contains(.visible) == true { ask(600) }
    lay(nestAt); paper()
    let now = plans.map { "\($0) \($0.live) \($0.meters.map(\.known))" }
    if now != gauged, let g = heap?.glass, let i = Int(g.stop.id.suffix(1)), gauged.indices.contains(i), gauged[i] != now[i] { swap(&heap, mound(i)) }
    gauged = now
  }
  func ask(_ gap: TimeInterval) { Asker.ask(gap) { [weak self] in self?.refresh() } }
}
