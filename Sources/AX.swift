import AppKit
import ApplicationServices
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

typealias Obj = [String: Any]
struct Failure: Error, CustomStringConvertible {
  let description: String
  init(_ message: String) { description = message }
}

func nap(_ seconds: Double) {
  RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
}
func waitFor<T>(_ limit: Double = 3, _ message: String, _ block: () throws -> T?) throws -> T {
  let deadline = Date().addingTimeInterval(limit)
  repeat {
    if let value = try block() { return value }
    nap(0.12)
  } while Date() < deadline
  throw Failure(message)
}

struct AX {
  let el: AXUIElement
  init(_ e: AXUIElement) { el = e }
  func attr(_ name: String) -> AnyObject? {
    var result: CFTypeRef?
    guard AXUIElementCopyAttributeValue(el, name as CFString, &result) == .success else {
      return nil
    }
    return result
  }
  func single(_ key: String) -> AX? {
    guard let a = attr(key), CFGetTypeID(a) == AXUIElementGetTypeID() else { return nil }
    return AX(a as! AXUIElement)
  }
  func array(_ key: String = "AXChildren") -> [AX] {
    ((attr(key) as? [AXUIElement]) ?? []).map { AX($0) }
  }
  var children: [AX] { array() }
  func str(_ name: String) -> String { attr(name) as? String ?? "" }
  var role: String { str("AXRole") }
  var id: String { str("AXIdentifier") }
  var title: String { str("AXTitle") }
  var value: String { str("AXValue") }
  var label: String {
    let t = title
    if !t.isEmpty { return t }
    let desc = str("AXDescription")
    return desc.isEmpty ? value : desc
  }
  var enabled: Bool { attr("AXEnabled") as? Bool ?? true }
  var selected: Bool { attr("AXSelected") as? Bool ?? false }
  var box: CGRect {
    var p = CGPoint.zero
    var s = CGSize.zero
    if let a = attr("AXPosition"), CFGetTypeID(a) == AXValueGetTypeID() {
      AXValueGetValue(a as! AXValue, .cgPoint, &p)
    }
    if let a = attr("AXSize"), CFGetTypeID(a) == AXValueGetTypeID() {
      AXValueGetValue(a as! AXValue, .cgSize, &s)
    }
    return CGRect(origin: p, size: s)
  }
  func press(_ action: String = "AXPress") throws {
    guard enabled else { throw Failure("控件不可用 \(id) \(label)") }
    let result = AXUIElementPerformAction(el, action as CFString)
    guard result == .success else { throw Failure("\(action) \(id) failed \(result.rawValue)") }
  }
  func write(_ value: AnyObject, _ name: String = "AXValue") throws {
    guard enabled else { throw Failure("控件不可用 \(id)") }
    let result = AXUIElementSetAttributeValue(el, name as CFString, value)
    guard result == .success else { throw Failure("\(id) \(name) failed \(result.rawValue)") }
  }
  func writable(_ name: String = "AXValue") -> Bool {
    var flag: DarwinBoolean = false
    return AXUIElementIsAttributeSettable(el, name as CFString, &flag) == .success && flag.boolValue
  }
  func walk(_ depth: Int = 13, _ count: Int = 800) -> [AX] {
    var out: [AX] = []
    func step(_ cur: AX, _ d: Int) {
      if out.count >= count { return }
      out.append(cur)
      guard d > 0 else { return }
      for a in cur.children.prefix(count - out.count) { step(a, d - 1) }
    }
    step(self, depth)
    return out
  }
  func find(_ depth: Int = 13, _ pred: (AX) -> Bool) -> AX? {
    var left = 1250
    func step(_ a: AX, _ d: Int) -> AX? {
      guard left > 0 else { return nil }
      left -= 1
      if pred(a) { return a }
      if d > 0 {
        for c in a.children { if let v = step(c, d - 1) { return v } }
      }
      return nil
    }
    return step(self, depth)
  }
  func byID(_ key: String) -> AX? { find { $0.id == key } }
}
let bundleID = "com.skylum.luminarneomas"
let appPath = URL(fileURLWithPath: "/Applications/Luminar Neo.app")
let files = FileManager.default
let home = files.homeDirectoryForCurrentUser
let pictures = home.appendingPathComponent("Pictures/Luminar MCP", isDirectory: true)
func shortName(_ n: String) -> String { URL(fileURLWithPath: n).lastPathComponent }
func s(_ o: Obj, _ k: String) -> String { o[k] as? String ?? "" }
func b(_ o: Obj, _ k: String) -> Bool { o[k] as? Bool ?? false }
func json(_ object: Any) -> String {
  guard
    let data = try? JSONSerialization.data(
      withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
  else { return "{}" }
  return String(decoding: data, as: UTF8.self)
}
func activeApp() -> NSRunningApplication? {
  NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
    $0.bundleURL?.standardizedFileURL == appPath.standardizedFileURL
  }
}
struct Neo {
  let app: NSRunningApplication
  let ax: AX
  init() throws {
    guard AXIsProcessTrusted() else { throw Failure("macOS 未向启动 MCP 的宿主授予辅助功能权限。") }
    guard let running = activeApp() else { throw Failure("请打开 Mac App Store 版 Luminar Neo。") }
    app = running
    ax = AX(AXUIElementCreateApplication(running.processIdentifier))
    AXUIElementSetMessagingTimeout(ax.el, 3)
  }
  var windows: [AX] { ax.array("AXWindows") }
  var main: AX? {
    if let a = ax.single("AXMainWindow"), a.id == "MPLuminarMainWindowIdentifier" { return a }
    return windows.first { $0.id == "MPLuminarMainWindowIdentifier" }
  }
  var focused: AX? { ax.single("AXFocusedWindow") }
  var front: Bool {
    NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
  }
  func strips(_ w: AX) -> [AX] {
    guard let area = w.children.first(where: { $0.id == "_NS:8" && $0.role == "AXScrollArea" })
    else { return [] }
    return area.walk(5, 160).filter { $0.id == "MPTiledCollectionViewCell_stripe" }
  }
  func copies(_ photo: String) -> Obj {
    guard let w = main else { return [:] }
    let cells = strips(w)
    let hits = cells.enumerated().filter {
      $0.element.title == photo || $0.element.label == photo
        || $0.element.str("AXFilename") == photo
    }
    return ["visible": cells.count, "matches": hits.count, "indices": hits.map { $0.offset }]
  }
  var photo: String { main?.title ?? "" }
  func status() -> Obj {
    var o: Obj = [
      "bundle": bundleID,
      "version": Bundle(url: appPath)?.object(forInfoDictionaryKey: "CFBundleShortVersionString")
        ?? "?", "photo": photo, "frontmost": front,
      "windows": windows.map { [$0.id, $0.str("AXSubrole")] },
      "capture": CGPreflightScreenCaptureAccess(), "accessibility": AXIsProcessTrusted(),
    ]
    if let w = main {
      let c = w.children
      o["tab"] =
        c.flatMap { $0.role == "AXGroup" ? $0.children : [] }.first {
          $0.id.hasPrefix("NavigationPanel.Tab.") && $0.selected
        }?.id ?? ""
      o["previewBounds"] = NSStringFromRect(c.first { $0.id == "PreviewImage" }?.box ?? .zero)
      o["windowBounds"] = NSStringFromRect(w.box)
      o["sheet"] = c.contains { $0.role == "AXSheet" }
    }
    return o
  }
  func window(_ expected: String) throws -> AX {
    guard let w = main, !app.isTerminated, !expected.isEmpty, w.title == expected else {
      throw Failure("照片不匹配。期望 \(expected)，当前 \(photo)，已停止。")
    }
    guard w.array("AXSheets").isEmpty, !(focused?.attr("AXModal") as? Bool ?? false) else {
      throw Failure("请先处理 Luminar 的对话框。")
    }
    return w
  }
  func menu(_ group: String, _ item: String) throws {
    guard let bar = ax.single("AXMenuBar"),
      let parent = bar.children.first(where: { $0.id == "Main." + group }),
      let target = parent.byID(item)
    else { throw Failure("未找到菜单 \(item)") }
    if !target.enabled {
      try parent.press()
      nap(0.15)
      guard target.enabled else {
        try? parent.children.first?.press("AXCancel")
        throw Failure("命令不可用 \(item)。")
      }
    }
    try target.press()
    nap(0.45)
  }
}
let fileTypes: Set<String> = [
  "jpg", "jpeg", "arw", "nef", "cr2", "cr3", "raf", "dng", "rw2", "orf", "heif", "heic", "tif",
  "tiff", "png", "pef", "nrw", "srw",
]
func prepare(_ path: String) throws -> Obj {
  guard path.hasPrefix("/"), AXIsProcessTrusted(),
    Bundle(url: appPath)?.bundleIdentifier == bundleID
  else { throw Failure("需要绝对图片路径、Luminar 和辅助功能权限。") }
  let src = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
  let props = try src.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
  guard fileTypes.contains(src.pathExtension.lowercased()), props.isRegularFile == true,
    let bytes = props.fileSize, bytes > 0, bytes <= 1_500_000_000,
    let source = CGImageSourceCreateWithURL(src as CFURL, nil), CGImageSourceGetCount(source) > 0
  else { throw Failure("来源必须是可解码的照片。") }
  let folder = pictures.appendingPathComponent("Inputs", isDirectory: true)
  try files.createDirectory(at: folder, withIntermediateDirectories: true)
  let slug = String(src.deletingPathExtension().lastPathComponent.prefix(70)).replacingOccurrences(
    of: "\n", with: "_")
  let dst = folder.appendingPathComponent(
    "Neo-\(UUID().uuidString.prefix(8))-\(slug).\(src.pathExtension)")
  try files.copyItem(at: src, to: dst)
  try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dst.path)
  let options = NSWorkspace.OpenConfiguration()
  options.activates = true
  var done = false
  var why: String?
  NSWorkspace.shared.open([dst], withApplicationAt: appPath, configuration: options) { _, e in
    why = e?.localizedDescription
    done = true
  }
  _ = try waitFor(10, "打开超时，工作副本 \(dst.path)") { done ? true : nil }
  if let why = why { throw Failure(why + " " + dst.path) }
  let neo = try Neo()
  _ = try waitFor(22, "请在 Luminar 中查看工作副本 \(dst.path)") {
    neo.photo == dst.lastPathComponent ? true : nil
  }
  nap(0.7)
  guard neo.photo == dst.lastPathComponent else { throw Failure("当前照片已切换。工作副本 " + dst.path) }
  return ["photo": dst.lastPathComponent, "copy": dst.path, "source": src.path, "bytes": bytes]
}
