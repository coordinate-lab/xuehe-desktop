// 雪河：把 Claude 和反重力会话的进度挂在桌面河道上。只读本机文件，不联网。
import AppKit
import SQLite3

// MARK: 数据

struct Stop: Equatable {
  var id = "", title = "", recap = "", ask: String? = nil
  var time = Date.distantPast
  var running = false
  var agy: Bool { id.hasPrefix("agy_") }
  var go: String { id == "pen" ? "开新会话" : agy ? "去反重力" : running ? "去看看" : ask == nil ? "接着做" : "去回答" }
}

final class Source {
  let fm = FileManager.default
  let home = NSHomeDirectory()
  private var cards = [String: (Date, [String: Any]?)]()
  private var tails = [String: (Date, Tail)]()
  private var logs = [String: String]()
  struct Tail { var recap: String?, ask: String?, human = false }

  func load(_ n: Int) -> [Stop] {
    let root = home + "/Library/Application Support/Claude/claude-code-sessions"
    var found = [[String: Any]]()
    for case let rel as String in fm.enumerator(atPath: root)?.allObjects ?? []
    where rel.hasSuffix(".json") && (rel as NSString).lastPathComponent.hasPrefix("local_") {
      let path = root + "/" + rel
      guard let m = mtime(path) else { continue }
      if cards[path]?.0 != m {
        // 应用写到一半时会解析失败：沿用上一份，下次再读
        if let d = slim(path) { cards[path] = (m, d) } else if cards[path] == nil { continue }
      }
      if let d = cards[path]?.1 { found.append(d) }
    }
    found = found.filter { !($0["isArchived"] as? Bool ?? false) && $0["scheduledTaskId"] == nil }
    found.sort { num($0["lastActivityAt"]) > num($1["lastActivityAt"]) }
    // 正在跑的会话时间每秒都在变，按你最后一次说话的时间排，石头才不会来回跳
    return Array((found.prefix(n).map(stop) + gravity(n))
      .sorted { ($0.running ? 1 : 0, $0.time) > ($1.running ? 1 : 0, $1.time) }.prefix(n))
  }


  // 反重力：会话汇总在一个 SQLite 库里，正文在各自的 transcript.jsonl
  private var agy: (Date, [Stop])?
  private func gravity(_ n: Int) -> [Stop] {
    let root = home + "/.gemini/antigravity", path = root + "/conversation_summaries.db"
    guard let main = mtime(path) else { return [] }
    let m = max(main, mtime(path + "-wal") ?? main)  // 反重力开着时先写进 -wal
    if agy?.0 != m {
      // 应用正写到一半时会读失败：沿用上一份，下次再读
      guard let rows = rows(path, n * 3) else { return agy?.1 ?? [] }
      agy = (m, rows)
    }
    return agy!.1.filter { s in
      let note = (try? String(contentsOfFile: "\(root)/annotations/\(s.id.dropFirst(4)).pbtxt", encoding: .utf8)) ?? ""
      return !note.contains("archived:true")
    }.prefix(n).map { row in
      var s = row
      let log = "\(root)/brain/\(s.id.dropFirst(4))/.system_generated/logs/transcript.jsonl"
      guard let m = mtime(log) else { return s }
      if tails[log]?.0 != m { tails[log] = (m, last(log)) }
      let t = tails[log]!.1
      s.recap = t.recap ?? ""
      if !t.human, !s.running { s.ask = t.ask }
      return s
    }
  }

  private func rows(_ path: String, _ n: Int) -> [Stop]? {
    var db: OpaquePointer?, q: OpaquePointer?
    let how = fm.fileExists(atPath: path + "-wal") ? "mode=ro" : "immutable=1"
    let uri = URL(fileURLWithPath: path).absoluteString + "?" + how
    defer { sqlite3_finalize(q); sqlite3_close(db) }
    guard sqlite3_open_v2(uri, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK,
      sqlite3_prepare_v2(db, """
        select conversation_id, title, strftime('%s', last_modified_time), strftime('%s', last_user_input_time), status
        from conversation_summaries where nesting_depth = 0 and parent_conversation_id = '' and killed = 0 and title != ''
        order by last_modified_time desc limit \(n)
        """, -1, &q, nil) == SQLITE_OK else { return nil }
    var out = [Stop]()
    while true {
      let c = sqlite3_step(q)
      if c == SQLITE_DONE { return out }
      guard c == SQLITE_ROW else { return nil }
      func col(_ i: Int32) -> String { sqlite3_column_text(q, i).map { String(cString: $0) } ?? "" }
      var s = Stop()
      s.id = "agy_" + col(0); s.title = col(1); s.running = !col(4).hasSuffix("_IDLE")
      s.time = Date(timeIntervalSince1970: Double(col(s.running ? 3 : 2)) ?? 0)
      out.append(s)
    }
  }

  /// 反重力没有单独的收尾字段：第一段当作“停在哪”，结尾几句里的问句当作“等你答”
  private func last(_ path: String) -> Tail {
    var out = Tail()
    guard let h = FileHandle(forReadingAtPath: path), let end = try? h.seekToEnd() else { return out }
    defer { try? h.close() }
    let size: UInt64 = 1 << 20
    try? h.seek(toOffset: end > size ? end - size : 0)
    guard let data = try? h.readToEnd() else { return out }
    for line in data.split(separator: 10).reversed() {
      guard let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
      if o["type"] as? String == "USER_INPUT" { out.human = true }
      guard o["type"] as? String == "PLANNER_RESPONSE", let c = o["content"] as? String, !c.isEmpty else { continue }
      let lines = c.components(separatedBy: "\n").map(plain).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
// 第一段常常只是引子（以冒号收尾或很短），接着往下取，凑够能看懂的长度
      var head = ""
      // 小标题、表格、分隔线不进摘要
      let body = c.components(separatedBy: "\n").filter { $0.range(of: #"^\s*(#|\||-{3,})"#, options: .regularExpression) == nil }
      for l in body.map(plain).map({ $0.trimmingCharacters(in: .whitespaces) }) where !l.isEmpty {
        if head.count > 40, !head.hasSuffix("：") { break }
        head += head.isEmpty || "。：；！？".contains(head.last!) ? l : "；" + l
      }
      out.recap = head
      let parts = lines.joined(separator: "\n").replacingOccurrences(of: #"([。！？]|[!?](?=\s|$))"#, with: "$1\n", options: .regularExpression)
        .components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
      out.ask = parts.suffix(3).last { $0.hasSuffix("？") || $0.hasSuffix("?") }?.trimmingCharacters(in: .whitespaces)
      return out
    }
    return out
  }

  private func slim(_ path: String) -> [String: Any]? {
    guard let data = fm.contents(atPath: path),
      let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any], d["sessionId"] is String
    else { return nil }
    let keep = ["sessionId", "cliSessionId", "title", "isArchived", "scheduledTaskId", "lastActivityAt", "latestUserFrameAt", "turnWrapUp", "postTurnSummary"]
    return d.filter { keep.contains($0.key) && !($0.value is NSNull) }
  }

  private func stop(_ d: [String: Any]) -> Stop {
    var s = Stop()
    s.id = d["sessionId"] as? String ?? ""
    s.title = d["title"] as? String ?? "未命名"
    s.time = Date(timeIntervalSince1970: num(d["lastActivityAt"]) / 1000)
    let sum = d["postTurnSummary"] as? [String: Any]
    var tail = Tail()
    if let cli = d["cliSessionId"] as? String, let log = log(cli), let m = mtime(log) {
      if tails[log]?.0 != m { tails[log] = (m, read(log)) }
      tail = tails[log]!.1
      s.running = (tail.human || tail.recap == nil) && Date().timeIntervalSince(m) < 300 && sum == nil
      if s.running, num(d["latestUserFrameAt"]) > 0 { s.time = Date(timeIntervalSince1970: num(d["latestUserFrameAt"]) / 1000) }
    }
    let text = (d["turnWrapUp"] as? [String: Any])?["description"] as? String ?? tail.recap ?? sum?["status_detail"] as? String
    s.recap = plain(text ?? "")
    if !tail.human, !s.running { s.ask = tail.ask.map(plain) }
    return s
  }

  private func log(_ cli: String) -> String? {
    if let p = logs[cli], fm.fileExists(atPath: p) { return p }
    let root = home + "/.claude/projects"
    for dir in (try? fm.contentsOfDirectory(atPath: root)) ?? [] {
      let p = "\(root)/\(dir)/\(cli).jsonl"
      if fm.fileExists(atPath: p) { logs[cli] = p; return p }
    }
    return nil
  }

  /// 只读日志末尾：最后一次收尾，以及之后你有没有再说话
  private func read(_ path: String) -> Tail {
    var out = Tail()
    guard let h = FileHandle(forReadingAtPath: path), let end = try? h.seekToEnd() else { return out }
    defer { try? h.close() }
    let size: UInt64 = 3 << 20
    try? h.seek(toOffset: end > size ? end - size : 0)
    guard let data = try? h.readToEnd() else { return out }
    let wrap = Data("wrap_up".utf8), human = Data("\"human\"".utf8)
    for line in data.split(separator: 10) where line.range(of: wrap) != nil || line.range(of: human) != nil {
      guard let o = try? JSONSerialization.jsonObject(with: line) as? [String: Any], o["isSidechain"] as? Bool != true else { continue }
      if o["type"] as? String == "user", (o["origin"] as? [String: Any])?["kind"] as? String == "human" { out.human = true }
      for b in (o["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
      where b["type"] as? String == "tool_use" && (b["name"] as? String ?? "").hasSuffix("wrap_up") {
        let i = b["input"] as? [String: Any]
        out = Tail(recap: i?["recap"] as? String, ask: i?["ask"] as? String, human: false)
      }
    }
    return out
  }

  private func mtime(_ p: String) -> Date? { (try? fm.attributesOfItem(atPath: p))?[.modificationDate] as? Date }
  private func num(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
  private func plain(_ s: String) -> String {
    s.replacingOccurrences(of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression)
      .replacingOccurrences(of: #"[`*]|^\s*[-#>]+\s*"#, with: "", options: .regularExpression)
      .replacingOccurrences(of: "\\$", with: "$")
      .replacingOccurrences(of: "\n", with: " ")
  }
}

// MARK: 画面。坐标按 1512×982 的壁纸量出，左上角为原点

struct Bend { let x, y, lx, ly, w: CGFloat; let right: Bool }
let bends = [
  Bend(x: 1325, y: 241, lx: 1334, ly: 206, w: 176, right: true),
  Bend(x: 1277, y: 298, lx: 1300, ly: 314, w: 150, right: false),
  Bend(x: 1158, y: 392, lx: 1180, ly: 408, w: 200, right: false),
  Bend(x: 1058, y: 470, lx: 1080, ly: 492, w: 220, right: false),
  Bend(x: 1062, y: 324, lx: 1006, ly: 290, w: 220, right: false),
  Bend(x: 962, y: 360, lx: 946, ly: 330, w: 176, right: true),
  Bend(x: 888, y: 440, lx: 868, ly: 442, w: 108, right: true),
  Bend(x: 930, y: 588, lx: 954, ly: 592, w: 240, right: false),
  Bend(x: 855, y: 572, lx: 892, ly: 540, w: 106, right: true),
  Bend(x: 757, y: 619, lx: 772, ly: 654, w: 180, right: false),
]
let ink = NSColor(srgbRed: 0.114, green: 0.102, blue: 0.090, alpha: 1)
let soft = NSColor(srgbRed: 0.33, green: 0.31, blue: 0.30, alpha: 1)
let red = NSColor(srgbRed: 0.66, green: 0.13, blue: 0.07, alpha: 1)

func song(_ s: CGFloat, bold: Bool = false) -> NSFont {
  NSFont(name: bold ? "STSongti-SC-Bold" : "STSongti-SC-Regular", size: s) ?? .systemFont(ofSize: s)
}
func text(_ s: String, _ f: NSFont, _ c: NSColor, line: CGFloat, right: Bool = false) -> NSAttributedString {
  let p = NSMutableParagraphStyle()
  p.minimumLineHeight = line; p.maximumLineHeight = line; p.alignment = right ? .right : .left
  return NSAttributedString(string: s, attributes: [.font: f, .foregroundColor: c, .paragraphStyle: p])
}
func height(_ a: NSAttributedString, _ w: CGFloat) -> CGFloat {
  ceil(a.boundingRect(with: NSSize(width: w, height: 4000), options: .usesLineFragmentOrigin).height)
}

func when(_ d: Date) -> String {
  let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN")
  let c = Calendar.current
  f.dateFormat = c.isDateInToday(d) ? "今天 HH:mm" : c.isDateInYesterday(d) ? "昨天 HH:mm" : "M 月 d 日 HH:mm"
  return f.string(from: d)
}

final class RiverView: NSView {
  var stops = [Stop](), hover: Int?
  var wall: NSImage?, afloat = false, logs = 0, steps = 0, heaps = [Heap](), onHeap: Int?
  static let boat = NSPoint(x: 584, y: 752), lamp = NSPoint(x: 608.9, y: 732.6)
  static let art = Dictionary(uniqueKeysWithValues: (["船", "船_灯", "石0", "石1", "石2", "石3", "帐篷", "火塘", "木墩", "柴0", "柴1", "柴2"] + (0..<18).map { "雪\($0 / 6)\($0 % 6)" }).compactMap { n in
    Bundle.main.image(forResource: n).map { (n, $0) }
  })
  override var isFlipped: Bool { true }

  /// 与系统“充满屏幕”同样的缩放：等比放大、居中裁切
  static func fit(_ s: NSSize) -> (k: CGFloat, dx: CGFloat, dy: CGFloat) {
    let k = max(s.width / 1512, s.height / 982)
    return (k, (s.width - 1512 * k) / 2, (s.height - 982 * k) / 2)
  }

  /// 只重画雪堆那一小块
  func smear() {
    let (k, dx, dy) = Self.fit(bounds.size)
    for h in heaps { setNeedsDisplay(NSRect(x: dx + (h.at.x - 36) * k, y: dy + (h.at.y - 36) * k, width: 72 * k, height: 72 * k)) }
  }
  override func draw(_ dirty: NSRect) {
    let (k, dx, dy) = Self.fit(bounds.size)
    let t = NSAffineTransform(); t.translateX(by: dx, yBy: dy); t.scale(by: k); t.concat()
    NSGraphicsContext.current?.imageInterpolation = .high
    wall?.draw(in: NSRect(x: 0, y: 0, width: 1512, height: 982), from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
    func put(_ n: String, _ p: NSPoint, _ d: CGFloat, _ a: CGFloat = 1) {
      Self.art[n]?.draw(in: NSRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d), from: .zero, operation: .sourceOver, fraction: a, respectFlipped: true, hints: nil)
    }
    // 石头：越久没碰越小
    for i in stops.indices.prefix(bends.count) {
      put("石\(i % 4)", NSPoint(x: bends[i].x, y: bends[i].y), (hover == i ? 38 : 34) - CGFloat(i) * 1.2)
    }
    Camp.draw(logs: logs, done: steps) { put($0, $1, $2) }
    // 额度雪堆：还没登录的那家只有个淡影
    for (i, h) in heaps.enumerated() { put("雪\(i)\(h.level ?? 5)", h.at, onHeap == i ? 65 : 60, h.level == nil ? 0.5 : 1) }
    if afloat { return }  // 船在水上，由水面那一层画
    let lit = stops.contains { $0.ask != nil }
    put(lit ? "船_灯" : "船", Self.boat, 116)
    if lit {
      let c = Self.lamp
      NSGradient(colors: [NSColor(srgbRed: 1, green: 0.22, blue: 0.10, alpha: 0.38), NSColor(srgbRed: 1, green: 0.22, blue: 0.10, alpha: 0)])?
        .draw(fromCenter: c, radius: 0, toCenter: c, radius: 10, options: [])
    }
  }
}

// MARK: 点击区。画面本身不接鼠标，只有石头、小船和玻璃能点

final class HitView: NSView {
  var act: (Int) -> Void = { _ in }, over: (Bool) -> Void = { _ in }, move: (NSPoint) -> Void = { _ in }
  var name = "" { didSet { setAccessibilityLabel(name) } }
  override init(frame: NSRect) {
    super.init(frame: frame)
    setAccessibilityElement(true); setAccessibilityRole(.button)
  }
  required init?(coder: NSCoder) { nil }
  override func draw(_ r: NSRect) { NSColor(white: 1, alpha: 0.012).setFill(); bounds.fill() }
  override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true }
  /// 能拖的：按下先不算数，挪开三点以上才是拖，没挪就算点
  var drag: ((NSPoint, Bool) -> Void)?
  private var from: NSPoint?, moved = false
  /// 点击区自己也在跟着走，所以认屏幕上的位置，不认窗口里的
  private func spot(_ e: NSEvent) -> NSPoint { e.cgEvent.map { NSPoint(x: $0.location.x, y: -$0.location.y) } ?? NSEvent.mouseLocation }
  override func mouseDown(with e: NSEvent) { if drag == nil { act(e.clickCount) } else { from = spot(e); moved = false } }
  override func mouseDragged(with e: NSEvent) { pull(e, false) }
  override func mouseUp(with e: NSEvent) {
    guard from != nil else { return }
    if moved { pull(e, true); NSCursor.pointingHand.set() } else { act(e.clickCount) }
    from = nil
  }
  private func pull(_ e: NSEvent, _ end: Bool) {
    guard let from, let drag else { return }
    let p = spot(e), d = NSPoint(x: p.x - from.x, y: p.y - from.y)
    if !moved, hypot(d.x, d.y) < 3 { return }
    moved = true; NSCursor.closedHand.set(); drag(d, end)
  }
  override func accessibilityPerformPress() -> Bool { act(1); return true }
  override func updateTrackingAreas() {
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect], owner: self))
  }
  override func mouseEntered(with e: NSEvent) { over(true) }
  override func mouseMoved(with e: NSEvent) { move(NSEvent.mouseLocation) }
  override func mouseExited(with e: NSEvent) { over(false) }
  override func cursorUpdate(with e: NSEvent) { NSCursor.pointingHand.set() }
  override func menu(for e: NSEvent) -> NSMenu? {
    let m = NSMenu()
    let app = NSApp.delegate as? App
    m.addItem(withTitle: "打开待办文件", action: #selector(App.files), keyEquivalent: "").target = app
    m.addItem(withTitle: "写一句，开新会话…", action: #selector(App.write), keyEquivalent: "").target = app
    m.addItem(.separator())
    for (t, k, a) in [("河水流动", "flow", #selector(App.flip(_:))), ("天色跟着时间变", "sky", #selector(App.flip(_:)))] {
      let i = m.addItem(withTitle: t, action: a, keyEquivalent: ""); i.target = app; i.representedObject = k; i.state = App.on(k) ? .on : .off
    }
    m.addItem(.separator())
    m.addItem(withTitle: "立即刷新", action: #selector(App.refresh), keyEquivalent: "").target = NSApp.delegate
    m.addItem(withTitle: "退出雪河", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    return m
  }
}

final class Panel: NSPanel {
  init(_ r: NSRect, _ v: NSView, up: Int, mouse: Bool) {
    super.init(contentRect: r, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    isOpaque = false; backgroundColor = .clear; hasShadow = false; hidesOnDeactivate = false; isReleasedWhenClosed = false
    ignoresMouseEvents = !mouse; animationBehavior = .none
    level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + up)
    collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
    contentView = v
  }
  var typing = false
  override var canBecomeKey: Bool { typing }
}

/// 桌面上的一片玻璃：画面一层窗口，点击区另算
final class Slab {
  let glass: Glass, view: GlassView, panel: Panel
  var hits = [Panel](), timer: Timer?, field: Panel?
  init(_ g: Glass, frame: NSRect, k: CGFloat, backing: CGFloat) {
    glass = g; view = GlassView(g, frame: NSRect(origin: .zero, size: frame.size), k: k, backing: backing)
    panel = Panel(frame, view, up: 2, mouse: false); panel.orderFront(nil)
    view.wake()
  }
  func close() { timer?.invalidate(); view.stop(); field?.close(); field = nil; (hits + [panel]).forEach { $0.close() }; hits = [] }
}

extension Glass {
  /// 从小船上递出来的一张纸：写一句，回车就开新会话
  static func pen() -> Glass {
    let s = Stop(id: "pen", title: "写一句，开新会话"), p = NSRect(x: 636, y: 640, width: 448, height: 146)
    return Glass(s, source: RiverView.lamp, seedR: 7, anchor: NSPoint(x: 640, y: 700), right: false, lamp: true,
      sheet: Sheet(panel: p, btn: NSRect(x: p.maxX - 26 - 90, y: p.maxY - 50, width: 90, height: 32)) {
        text(s.title, song(19, bold: true), ink, line: 27).draw(at: NSPoint(x: 26, y: 17))
        NSColor(srgbRed: 0.30, green: 0.38, blue: 0.50, alpha: 0.45).setFill()
        NSRect(x: 26, y: 83, width: p.width - 52, height: 1).fill()
        text("回车打开，Esc 收起", song(13), soft, line: 18).draw(at: NSPoint(x: 26, y: 103))
      })
  }
  static var line: NSRect { NSRect(x: 636 + 24, y: 640 + 51, width: 448 - 48, height: 28) }
  static func boat(_ s: Stop) -> Glass {
    Glass(s, source: RiverView.lamp, seedR: 7, anchor: NSPoint(x: 464, y: 802), right: false, lamp: true)
  }
  static func stone(_ s: Stop, _ i: Int) -> Glass {
    let b = bends[i]
    return Glass(s, source: NSPoint(x: b.x, y: b.y), seedR: 9, anchor: NSPoint(x: b.right ? b.lx + 14 : b.lx - 8, y: b.ly - 19), right: b.right, lamp: false)
  }
}

final class App: NSObject, NSApplicationDelegate, NSTextFieldDelegate, NSTextViewDelegate {
  let source = Source(), queue = DispatchQueue(label: "xuehe"), river = RiverView()
  let force = CommandLine.arguments.contains("--force")
  var art: Panel?, stones = [Panel](), timer: Timer?
  var boat: Slab?, stone: Slab?, fading = [Slab](), onStone: Int?, drawn = ""
  var water: WaterView?, plans = [Plan](), heap: Slab?, mounds = [Panel](), onHeap: Int?, grab: NSPoint?, gauged = [String](), pen: Slab?, box = NSTextField()
  let camp = Camp()
  var tent: Slab?, clock: Slab?, onCamp: String?, bell: Timer?, said = ""
  static let wall = NSHomeDirectory() + "/Library/Application Support/雪河/雪河壁纸.heic"

  func applicationDidFinishLaunching(_ n: Notification) {
    let ws = NSWorkspace.shared.notificationCenter
    for k in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification] {
      ws.addObserver(self, selector: #selector(refresh), name: k, object: nil)
    }
    NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    timer = Timer.scheduledTimer(timeInterval: 15, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
    timer?.tolerance = 3
    for k in [NSWorkspace.accessibilityDisplayOptionsDidChangeNotification] { ws.addObserver(self, selector: #selector(refresh), name: k, object: nil) }
    NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in self?.water?.pace() }
    refresh(); poke()
  }

  @objc func refresh() {
    queue.async { [self] in
      let s = source.load(bends.count), u = source.plans()
      DispatchQueue.main.async { self.plans = u; self.apply(s) }
    }
  }

  /// 调试：--at 21.5 看那个钟点的天色；--try 待办,字:买菜,做完：买菜 每两秒替你做一步
  static func arg(_ k: String) -> String? { CommandLine.arguments.firstIndex(of: k).flatMap { CommandLine.arguments.indices.contains($0 + 1) ? CommandLine.arguments[$0 + 1] : nil } }
  static var clock: Date { arg("--at").flatMap(Double.init).map { Calendar.current.startOfDay(for: Date()).addingTimeInterval($0 * 3600) } ?? Date() }
  func poke() {
    for (i, t) in (Self.arg("--try") ?? "").split(separator: ",").map(String.init).enumerated() {
      DispatchQueue.main.asyncAfter(deadline: .now() + 3 + Double(i) * 2) { [self] in
        if t == "写一句" { write() } else if t.hasPrefix("字:") {
          let f = [tent, pen].compactMap { $0?.field }.first
          print("键盘焦点", f?.isKeyWindow ?? false)
          guard let e = f?.firstResponder as? NSTextView else { print("没有输入框"); return }
          e.insertText(String(t.dropFirst(2)), replacementRange: e.selectedRange())
          if tent?.glass.stop.id == "todo" { e.doCommand(by: #selector(NSResponder.insertNewline(_:))) }
        } else if t.hasPrefix("指:") {
          ((stones + mounds).compactMap { $0.contentView as? HitView }.first { $0.name == String(t.dropFirst(2)) })?.over(true)
        } else if t == "变" {
          // 摊开着的那条做完了、摘要也换了，同时整条河重新排队
          let id = stone?.glass.stop.id
          apply(river.stops.map { var x = $0; if x.id == id { x.running = false; x.recap = "刚做完：这是换进来的新摘要。"; x.time = Date() }; return x }.reversed())
        } else if t.hasPrefix("拖:") {
          // 拖:Claude额度:-300:200 按住它往左 300、往下 200，分二十小步，走真的鼠标事件
          let v = t.split(separator: ":").map(String.init), all = mounds + [heap].compactMap { $0 }.flatMap(\.hits)
          guard let w = all.last(where: { ($0.contentView as? HitView)?.name == v[1] }) else { print("没找到", v[1]); return }
          let p = NSPoint(x: w.frame.midX, y: w.frame.midY)
          for j in 0...21 { DispatchQueue.main.asyncAfter(deadline: .now() + Double(j) * 0.03) {
            let u = Double(min(j, 20)) / 20, q = NSPoint(x: p.x + Double(v[2])! * u - w.frame.minX, y: p.y - Double(v[3])! * u - w.frame.minY)
            NSEvent.mouseEvent(with: j == 0 ? .leftMouseDown : j == 21 ? .leftMouseUp : .leftMouseDragged, location: q, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1).map(w.sendEvent)
            if j == 21 { print("放在", self.nestAt) }
          } }
        } else if t.hasPrefix("快进:") { camp.end = Date().addingTimeInterval(Double(t.dropFirst(3))!); kindle() } else {
          let all = stones + mounds + [boat, stone, pen, tent, clock, heap].compactMap { $0 }.flatMap(\.hits)
          let v = all.compactMap { $0.contentView as? HitView }.last { $0.name == t }; v?.act(1); if v == nil { print("没找到", t) }
        }
        print(t, "| 待办", camp.todos.count, "做完", camp.done, "剩", Int(camp.left)); fflush(stdout)
      }
    }
  }

  static func on(_ k: String) -> Bool { UserDefaults.standard.object(forKey: k) as? Bool ?? true }
  @objc func flip(_ i: NSMenuItem) {
    guard let k = i.representedObject as? String else { return }
    UserDefaults.standard.set(!Self.on(k), forKey: k); tide()
  }

  /// 会变的水面：灯、正在做的水圈、冰、天色
  func tide() {
    guard let w = water else { return }
    w.lit = river.stops.contains { $0.ask != nil }
    w.running = Set(river.stops.indices.filter { river.stops[$0].running })
    w.ice = CGFloat((plans.first?.meters.filter(\.known).map(\.used).max() ?? 0) / 100)
    let sky = Self.on("sky") ? sky(Self.clock) : SIMD4<Float>()
    GPU.shared.night = sky; w.sky = sky
    w.pace()
    for s in [boat, stone, pen, tent, clock, heap].compactMap({ $0 }) { s.view.wake() }
    gauge()
  }

  func apply(_ s: [Stop]) {
    // 只在雪河壁纸上出现；换成别的壁纸就自己收起来
    guard let screen = NSScreen.screens.first,
      force || NSWorkspace.shared.desktopImageURL(for: screen)?.standardizedFileURL.path == Self.wall
    else { close(); return }
    let moved = art?.frame != screen.frame
    camp.load()
    if !moved, s == river.stops { tide(); kindle(); return }
    if moved {
      close(); river.frame = NSRect(origin: .zero, size: screen.frame.size)
      let stage = NSView(frame: river.frame)
      if let img = NSImage(contentsOfFile: Self.wall) ?? NSImage(contentsOfFile: Bundle.main.bundlePath + "/../../雪河壁纸.heic") {
        let w = autoreleasepool { WaterView(img, frame: river.frame, backing: screen.backingScaleFactor) }
        water = w; stage.addSubview(w); river.afloat = true
      }
      stage.addSubview(river); if let w = water { stage.addSubview(w.deck) }
      art = Panel(screen.frame, stage, up: -1, mouse: false)  // 在壁纸之上、文件夹图标之下
     ; art?.orderFront(nil)
    }
    let old = river.stops
    river.stops = s; river.needsDisplay = true
// 贴图里只有石头和船灯会变，别的变化不用重做
    paper()
    tide()
    if s.map(\.id) != old.map(\.id) || moved { place() }
    kindle()
    // 正看着的会话变了：玻璃留在原地，只换里面的字
    if let g = stone?.glass, !s.contains(g.stop) {
      if let x = s.first(where: { $0.id == g.stop.id }), let i = bends.firstIndex(where: { NSPoint(x: $0.x, y: $0.y) == g.source }) { swap(&stone, .stone(x, i)) } else { drop(&stone) }
    }
    let wait = s.filter { $0.ask != nil }
    if let g = boat?.glass, !wait.contains(g.stop) {
      if let x = wait.first(where: { $0.id == g.stop.id }) { swap(&boat, .boat(x)) } else { drop(&boat) }
    }
    if boat == nil, let w = wait.first { boat = pour(.boat(w)) }
  }

  func paper() {
    let s = river.stops, look = "\(s.count) \(s.contains { $0.ask != nil }) \(river.logs) \(river.steps) \(river.heaps)"
    if look == drawn { return }
    drawn = look
    autoreleasepool { GPU.shared.wall = scene(s, NSImage(contentsOfFile: Self.wall) ?? NSImage(contentsOfFile: Bundle.main.bundlePath + "/../../雪河壁纸.heic"), logs: river.logs, steps: river.steps, heaps: river.heaps) }
  }

  func close() {
    bell?.invalidate(); bell = nil; water?.stop(); water = nil; drawn = ""
    ([boat, stone, pen, tent, clock, heap].compactMap { $0 } + fading).forEach { $0.close() }; heap = nil; mounds.forEach { $0.close() }; mounds = []; grab = nil; river.heaps = []; tent = nil; clock = nil; boat = nil; stone = nil; pen = nil; fading = []
    (stones + [art].compactMap { $0 }).forEach { $0.close() }; stones = []; art = nil; river.stops = []
  }

  func global(_ r: NSRect) -> NSRect {
    let f = art?.frame ?? .zero, (k, dx, dy) = RiverView.fit(f.size)
    return NSRect(x: f.minX + dx + r.minX * k, y: f.maxY - dy - r.maxY * k, width: r.width * k, height: r.height * k)
  }
  func local(_ p: NSPoint) -> NSPoint {
    let f = art?.frame ?? .zero, (k, dx, dy) = RiverView.fit(f.size)
    return NSPoint(x: (p.x - f.minX - dx) / k, y: (f.maxY - dy - p.y) / k)
  }

  func hit(_ r: NSRect, _ name: String, up: Int, act: @escaping (Int) -> Void, over: @escaping (Bool) -> Void, move: @escaping (NSPoint) -> Void = { _ in }, drag: ((NSPoint, Bool) -> Void)? = nil) -> Panel {
    let v = HitView(); v.name = name; v.act = act; v.over = over; v.move = move; v.drag = drag
    let p = Panel(global(r), v, up: up, mouse: true); p.orderFront(nil)
    return p
  }

  func place() {
    stones.forEach { $0.close() }; stones = []
    for (i, s) in river.stops.enumerated() {
      let b = bends[i]
      stones.append(hit(NSRect(x: b.x - 16, y: b.y - 16, width: 32, height: 32), s.title, up: 3,
        act: { [weak self] n in
          guard let self else { return }
          if n > 1 { open(s.id); return }
          if stone?.glass.stop.id != s.id { drop(&stone); stone = pour(.stone(river.stops[i], i)) }
          stone.map(toggle)
        },
        over: { [weak self] on in
          guard let self else { return }
          onStone = on ? i : nil; river.hover = onStone; river.needsDisplay = true
          if !on { ebb(); return }
          if let g = stone?.glass, g.isOpen || g.stop.id == s.id { return }
          drop(&stone); stone = pour(.stone(river.stops[i], i))
        }))
    }
    // 点小船：展开或收起；有几件事在等你，就接着看下一件
    let b = RiverView.boat
    stones.append(hit(NSRect(x: b.x - 32, y: b.y - 26, width: 64, height: 50), "小船", up: 3, act: { [weak self] _ in
      guard let self else { return }
      guard let g = boat?.glass else { pen == nil ? write() : drop(&pen); return }
      let wait = river.stops.filter { $0.ask != nil }
      if g.isOpen, wait.count > 1, let i = wait.firstIndex(of: g.stop) {
        drop(&boat); boat = pour(.boat(wait[(i + 1) % wait.count]))
      }
      boat.map(toggle)
    }, over: { _ in }))
    // 上游结冰的那一段也是 Claude 的额度，点它等于点 Claude 的雪堆
    stones.append(hit(NSRect(x: 508, y: 24, width: 84, height: 150), "冰", up: 3, act: { [weak self] n in if n == 1 { self?.press(0) } }, over: { _ in }))
    pitch()
  }

  func pour(_ g: Glass) -> Slab {
    let (k, _, _) = RiverView.fit(art?.frame.size ?? .zero)
    let s = Slab(g, frame: global(g.area), k: k, backing: NSScreen.screens.first?.backingScaleFactor ?? 2)
    aim(s); return s
  }

  /// 点击区跟着玻璃当前的形状走
  func aim(_ s: Slab) {
    s.hits.forEach { $0.close() }; s.hits = []
    let g = s.glass
    if g.leaving { return }
    s.hits.append(hit(g.target, g.stop.title, up: 4, act: { [weak self, weak s] n in
      guard let self, let s else { return }
      if g.stop.id == "pen" { s.field?.makeKey(); return }
      // 点小玻璃和点柴堆、帐篷是一回事：都要带出输入框
      if ["todo", "memo", "fire"].contains(g.stop.id) { if g.isOpen { s.field?.makeKey() } else { show(g.stop.id) }; return }
      if g.stop.id.hasPrefix("heap") { if n == 1 { toggle(s) }; return }
      n > 1 ? open(g.stop.id) : toggle(s)
    }, over: { [weak self, weak s] on in g.over = on; s?.view.wake(); if !on { self?.ebb(); self?.settle() } },
      move: { [weak self, weak s] p in if let self { g.point(local(p)); s?.view.wake() } }, drag: g.isOpen && g.stop.id.hasPrefix("heap") ? { [weak self] d, end in self?.haul(d, end) } : nil))
    if g.isOpen {
      if g.btn.width > 1 { s.hits.append(hit(g.btn, g.sheet.map { $0.label.isEmpty ? g.stop.go : $0.label } ?? g.stop.go, up: 5, act: { [weak self] _ in self?.open(g.stop.id) },
        over: { [weak s] on in g.overBtn = on; g.over = on || g.over; s?.view.wake() })) }
      for (r, name, act) in g.sheet?.spots ?? [] {
        s.hits.append(hit(r, name, up: 5, act: { _ in act() }, over: { [weak s] on in g.over = on || g.over; s?.view.wake() }, move: { [weak self, weak s] p in if let self { g.point(local(p)); s?.view.wake() } }))
      }
    }
  }

  func swap(_ s: inout Slab?, _ g: Glass) {
    guard let old = s else { return }
    g.take(old.glass)
    let new = pour(g), due = old.timer?.isValid == true ? old.timer?.fireDate : nil
    old.close(); s = new
    if g.isOpen { doze(new, max(5, due?.timeIntervalSinceNow ?? 60)) }
  }

  func doze(_ s: Slab, _ t: TimeInterval) {
    s.timer = Timer.scheduledTimer(withTimeInterval: t, repeats: false) { [weak self, weak s] _ in
      if let self, let s, s.glass.isOpen { toggle(s) }
    }
  }

  func toggle(_ s: Slab) {
    if Self.arg("--try") != nil { print(s.glass.isOpen ? "收起" : "摊开", s.glass.stop.title, "| 真鼠标", NSApp.currentEvent?.type == .leftMouseDown); fflush(stdout) }
    s.glass.toggle(); s.view.wake(); aim(s); s.timer?.invalidate()
    guard s.glass.isOpen else { shut(s); ebb(); settle(); return }
    // 营地和会话的玻璃可以同时摊着，除非叠到一起
    let mine = [tent, clock].contains { $0 === s }
    for o in [tent, clock, boat, stone, heap].compactMap({ $0 }) where o !== s && o.glass.isOpen && (([tent, clock].contains { $0 === o }) && mine || o.glass.panel.intersects(s.glass.panel)) { toggle(o) }
    if mine { return }
    if s === heap { ask(60); doze(s, 60); return }
    // 一次只摊开一片；一分钟不管，自己收起
    if s.glass.stop.id != "pen" { drop(&pen) } else { for o in [boat, stone].compactMap({ $0 }) where o.glass.isOpen { toggle(o) }; return }
    for o in [boat, stone].compactMap({ $0 }) where o !== s && o.glass.isOpen { toggle(o) }
    doze(s, 60)
  }

  /// 鼠标离开石头（或雪堆）和它的玻璃片刻后，玻璃流回去
  func ebb() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
      guard let self else { return }
      if let g = heap?.glass, !g.isOpen, !g.over, onHeap.map({ "heap\($0)" }) != g.stop.id { drop(&heap) }
      guard let g = stone?.glass, !g.isOpen, !g.over else { return }
      if let i = onStone, river.stops.indices.contains(i), river.stops[i].id == g.stop.id { return }
      drop(&stone)
    }
  }

  func drop(_ s: inout Slab?) {
    guard let x = s else { return }
    shut(x)
    s = nil; x.timer?.invalidate(); x.glass.leave(); aim(x); fading.append(x)
    x.view.ended = { [weak self, weak x] in x?.close(); self?.fading.removeAll { $0 === x } }
    x.view.wake()
  }

  @objc func files() {
    let u = [Camp.todoFile, Camp.noteFile].filter { FileManager.default.fileExists(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    NSWorkspace.shared.activateFileViewerSelecting(u.isEmpty ? [URL(fileURLWithPath: Camp.dir)] : u)
  }
  /// 小船上写一句：玻璃淌开后，输入框落在横线上
  @objc func write() {
    if let pen { pen.field?.makeKey(); return }
    let p = pour(.pen()); pen = p; toggle(p)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) { [weak self, weak p] in
      guard let self, let p, pen === p else { return }
      let r = global(Glass.line), (k, _, _) = RiverView.fit(art?.frame.size ?? .zero)
      box = Self.line(r.size, "想到什么，先丢进河里", k)
      box.appearance = NSAppearance(named: .aqua); box.delegate = self
      let f = Panel(r, box, up: 6, mouse: true); f.typing = true; p.field = f
      f.makeKeyAndOrderFront(nil); f.makeFirstResponder(box)
    }
  }
  func control(_ c: NSControl, textView: NSTextView, doCommandBy s: Selector) -> Bool {
    if c.identifier?.rawValue == "todo" {
      if s == #selector(NSResponder.cancelOperation(_:)) { c.stringValue = ""; tent.map(fold); return true }
      guard s == #selector(NSResponder.insertNewline(_:)) else { return false }
      let t = c.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      if !t.isEmpty { camp.add(t); c.stringValue = ""; kindle() }
      return true
    }
    if s == #selector(NSResponder.insertNewline(_:)) { open("pen"); return true }
    if s == #selector(NSResponder.cancelOperation(_:)) { drop(&pen); return true }
    return false
  }

  func open(_ id: String) {
    if id == "todo" || id == "memo" { tent.map(fold); return }
    if id == "fire" { douse(); return }
    if id == "pen" {
      let q = box.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
      var u = URLComponents(string: "claude://code/new")!; u.queryItems = q.isEmpty ? nil : [URLQueryItem(name: "q", value: q)]
      // 问号后面的加号会被当成空格，单独转一下
      u.percentEncodedQuery = u.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
      if let url = u.url { NSWorkspace.shared.open(url) }
      drop(&pen); return
    }
    // 反重力没有“打开某条会话”的链接，只能把应用叫到前面
    if id.hasPrefix("agy_") {
      if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.antigravity") {
        NSWorkspace.shared.openApplication(at: u, configuration: .init())
      }
      return
    }
    guard id.range(of: #"^local_[0-9A-Za-z-]+$"#, options: .regularExpression) != nil,
      let u = URL(string: "claude://code/continue?session=\(id)") else { return }
    NSWorkspace.shared.open(u)
  }
}

// MARK: 离屏渲染，用来出效果图和动效视频

func scene(_ s: [Stop], _ wall: NSImage?, hover: Int? = nil, logs: Int = 0, steps: Int = 0, heaps: [Heap] = []) -> MTLTexture {
  GPU.shared.texture(NSSize(width: 1512, height: 982), scale: 2) { base(s, wall, hover, logs, steps, heaps) }
}
func base(_ s: [Stop], _ wall: NSImage?, _ hover: Int?, _ logs: Int = 0, _ steps: Int = 0, _ heaps: [Heap] = []) {
  let v = RiverView(frame: NSRect(x: 0, y: 0, width: 1512, height: 982))
  v.wall = wall; v.stops = s; v.hover = hover; v.logs = logs; v.steps = steps; v.heaps = heaps; v.draw(v.bounds)
}

final class Studio {
  let k: CGFloat, w: Int, h: Int, wall: NSImage?
  init(_ path: String, width: Int) { w = width; k = CGFloat(width) / 1512; h = Int(982 * k) / 2 * 2; wall = NSImage(contentsOfFile: path) }

  func still(_ s: [Stop], _ hover: Int?) -> CGImage {
    let c = GPU.shared.canvas(w, h)
    c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: k, y: -k)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    base(s, wall, hover)
    return c.makeImage()!
  }
  func frame(_ bg: CGImage, _ gs: [Glass], cursor: NSPoint?) -> CGContext {
    let c = GPU.shared.canvas(w, h)
    c.draw(bg, in: CGRect(x: 0, y: 0, width: w, height: h))
    for g in gs {
      let ox = (g.area.minX * k).rounded(), oy = (g.area.minY * k).rounded()
      let gw = Int(g.area.width * k), gh = Int(g.area.height * k)
      let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: gw, height: gh, mipmapped: false)
      d.usage = .renderTarget; d.storageMode = .shared
      let t = GPU.shared.device.makeTexture(descriptor: d)!
      GPU.shared.render(g, g.uniforms(org: NSPoint(x: ox / k, y: oy / k), scale: k), to: t) { $0.commit(); $0.waitUntilCompleted() }
      let l = GPU.shared.canvas(gw, gh)
      t.getBytes(l.data!, bytesPerRow: l.bytesPerRow, from: MTLRegionMake2D(0, 0, gw, gh), mipmapLevel: 0)
      c.draw(l.makeImage()!, in: CGRect(x: ox, y: CGFloat(h) - oy - CGFloat(gh), width: CGFloat(gw), height: CGFloat(gh)))
    }
    if let p = cursor {
      // 系统箭头在后台进程里取不到图，照样子画一个
      let pts: [(CGFloat, CGFloat)] = [(0, 0), (0, 17), (4, 13.2), (6.6, 19.2), (9.2, 18.1), (6.7, 12.3), (12.2, 12.3)]
      c.saveGState(); c.translateBy(x: p.x * k, y: CGFloat(h) - p.y * k); c.scaleBy(x: k * 1.3, y: -k * 1.3)
      c.setShadow(offset: CGSize(width: 0, height: -2), blur: 4, color: CGColor(gray: 0, alpha: 0.45))
      c.addLines(between: pts.map { CGPoint(x: $0.0, y: $0.1) }); c.closePath()
      c.setFillColor(.black); c.setStrokeColor(.white); c.setLineWidth(1.6); c.setLineJoin(.round); c.drawPath(using: .fillStroke)
      c.restoreGState()
    }
    return c
  }
}

// MARK: 入口

let args = CommandLine.arguments
if args.contains("--dump") {
  for s in Source().load(bends.count) { print([s.id, "\(s.time)", s.running ? "正在做" : "", s.title, s.recap, s.ask ?? ""].joined(separator: " | ")) }
} else if let i = args.firstIndex(of: "--folder-icon"), args.count > i + 1 {
  // --folder-icon 文件夹 [图标.png]：不给图标就恢复系统原样
  let ok = NSWorkspace.shared.setIcon(args.count > i + 2 ? NSImage(contentsOfFile: args[i + 2]) : nil, forFile: args[i + 1])
  print(ok ? "图标已换" : "没换成"); exit(ok ? 0 : 1)
} else if args.contains("--set-wallpaper") {
  try! NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: App.wall), for: NSScreen.screens[0], options: [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue, .allowClipping: true])
} else if let i = args.firstIndex(of: "--still"), args.count > i + 3 {
  // --still 壁纸 输出.png 状态：quiet、boat、第几颗石头；后面带 + 表示展开
  let st = Studio(args[i + 1], width: 3024), m = args[i + 3], open = m.hasSuffix("+"), n = Int(m.replacingOccurrences(of: "+", with: ""))
  var s = Source().load(bends.count)
  if m == "quiet" { for j in s.indices { s[j].ask = nil } }
  GPU.shared.wall = scene(s, st.wall)
  var gs = [Glass]()
  if let w = s.first(where: { $0.ask != nil }) { gs.append(.boat(w)); if n == nil, open { gs[0].toggle() } }
  if let n { gs.append(.stone(s[n], n)); if open { gs.last!.toggle() } }
  for _ in 0..<400 { gs.forEach { _ = $0.step(1.0 / 60) } }
  let c = st.frame(st.still(s, n), gs, cursor: nil)
  try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[i + 2]))
} else if let i = args.firstIndex(of: "--river"), args.count > i + 6 {
  // --river 壁纸 输出文件夹 起始秒 帧数 每秒帧数 封冻程度：只看水面
  let wall = NSImage(contentsOfFile: args[i + 1])!, w = Water(wall), n = Int(args[i + 4])!, fps = Double(args[i + 5])!
  w.ice = CGFloat(Double(args[i + 6])!); w.running = [3: 1]
  let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 3024, height: 1964, mipmapped: false); d.usage = .renderTarget; d.storageMode = .shared
  let t = GPU.shared.device.makeTexture(descriptor: d)!, st = Studio(args[i + 1], width: 3024)
  let quiet = Array(Source().load(bends.count)).map { var x = $0; x.ask = nil; return x }
  let v = RiverView(frame: NSRect(x: 0, y: 0, width: 1512, height: 982)); v.stops = quiet
  let over = GPU.shared.canvas(3024, 1964); over.translateBy(x: 0, y: 1964); over.scaleBy(x: 2, y: -2)
  NSGraphicsContext.current = NSGraphicsContext(cgContext: over, flipped: true); v.draw(v.bounds)
  let bare = GPU.shared.canvas(3024, 1964); bare.draw(wall.cgImage(forProposedRect: nil, context: nil, hints: nil)!, in: CGRect(x: 0, y: 0, width: 3024, height: 1964))
  let bg = bare.makeImage()!, top = over.makeImage()!; _ = st
  for f in 0..<n {
    w.t = Double(args[i + 3])! + Double(f) / fps
    var ms = 0.0; w.render([(t, NSRect(x: 0, y: 0, width: 1512, height: 982))]) { $0.commit(); $0.waitUntilCompleted(); ms = ($0.gpuEndTime - $0.gpuStartTime) * 1000 }
    let c = GPU.shared.canvas(3024, 1964), l = GPU.shared.canvas(3024, 1964), r = CGRect(x: 0, y: 0, width: 3024, height: 1964)
    t.getBytes(l.data!, bytesPerRow: l.bytesPerRow, from: MTLRegionMake2D(0, 0, 3024, 1964), mipmapLevel: 0)
    for x in [bg, l.makeImage()!, top] { c.draw(x, in: r) }
    try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .jpeg, properties: [.compressionFactor: 0.92])!.write(to: URL(fileURLWithPath: String(format: "%@/%04d.jpg", args[i + 2], f)))
    if f < 3 { print("GPU 毫秒", ms) }
  }
} else if let i = args.firstIndex(of: "--film"), args.count > i + 3 {
  // --film 壁纸 宽度 第几颗石头：把一段真实动效按每秒 60 帧输出到标准输出（bgra）
  let st = Studio(args[i + 1], width: Int(args[i + 2])!), n = Int(args[i + 3])!
  let s = Source().load(bends.count), q = s.map { var x = $0; x.ask = nil; return x }
  let bg = [st.still(q, nil), st.still(s, nil), st.still(s, n)]
  GPU.shared.wall = scene(s, st.wall)
  guard let w = s.first(where: { $0.ask != nil }) else { fatalError("现在没有在等你答的会话") }
  let a = Glass.boat(w), b = Glass.stone(s[n], n)
  let sp = NSPoint(x: bends[n].x, y: bends[n].y)
  // 鼠标路径：时间、位置
  let path: [(Double, NSPoint)] = [(0, NSPoint(x: 1010, y: 640)), (2.3, NSPoint(x: 1010, y: 640)), (3.1, NSPoint(x: a.pill.midX + 40, y: a.pill.midY + 4)), (3.6, NSPoint(x: a.pill.midX + 40, y: a.pill.midY + 4)),
    (4.9, NSPoint(x: a.pill.midX + 60, y: a.pill.midY + 6)), (5.7, NSPoint(x: a.btn.midX - 60, y: a.btn.minY - 26)), (6.5, NSPoint(x: a.pill.midX + 20, y: a.pill.midY + 6)), (6.9, NSPoint(x: a.pill.midX + 20, y: a.pill.midY + 6)),
    (8.2, NSPoint(x: sp.x + 1, y: sp.y + 1)), (9.2, NSPoint(x: sp.x + 1, y: sp.y + 1)), (11.9, NSPoint(x: sp.x + 1, y: sp.y + 1)), (12.8, NSPoint(x: 1120, y: 660)), (15, NSPoint(x: 1120, y: 660))]
  func at(_ t: Double) -> NSPoint {
    for j in 1..<path.count where t <= path[j].0 {
      let (t0, p0) = path[j - 1], (t1, p1) = path[j], u = (t - t0) / max(0.001, t1 - t0), e = u * u * (3 - 2 * u)
      return NSPoint(x: p0.x + (p1.x - p0.x) * e, y: p0.y + (p1.y - p0.y) * e)
    }
    return path.last!.1
  }
  var done = Set<String>()
  func once(_ k: String, _ t: Double, _ when: Double, _ f: () -> Void) { if t >= when, done.insert(k).inserted { f() } }
  for f in 0..<Int(14.6 * 60) {
    let t = Double(f) / 60, p = at(t)
    once("a+", t, 3.5) { a.toggle() }; once("a-", t, 6.8) { a.toggle() }
    once("b+", t, 9.2) { b.toggle() }; once("b-", t, 11.7) { b.toggle() }; once("b.", t, 12.7) { b.leave() }
    a.over = a.target.contains(p) && !a.leaving; b.over = !b.leaving && (b.target.contains(p) || hypot(p.x - sp.x, p.y - sp.y) < 16)
    a.point(p); b.point(p)
    var gs = [Glass]()
    if t > 0.9 { _ = a.step(1.0 / 60); gs.append(a) }
    if t > 8.15, !b.gone { _ = b.step(1.0 / 60); gs.append(b) }
    let c = st.frame(bg[t < 0.7 ? 0 : t > 8.1 && t < 12.2 ? 2 : 1], gs, cursor: p)
    FileHandle.standardOutput.write(Data(bytesNoCopy: c.data!, count: c.bytesPerRow * st.h, deallocator: .none))
  }
} else {
  let app = NSApplication.shared, d = App()
  app.delegate = d; app.setActivationPolicy(.accessory); app.run()
}
