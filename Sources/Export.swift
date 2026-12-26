import AppKit
import Foundation
import ImageIO

extension Neo {
  func panelForSave() -> AX? {
    if let f = focused, f.id == "save-panel" { return f }
    if let a = main?.children.first(where: { $0.id == "save-panel" }) { return a }
    return windows.first { $0.id == "save-panel" }
  }
  func exportPhoto(_ args: Obj) throws -> Obj {
    let photo = s(args, "photo")
    let w = try window(photo)
    let root = home.appendingPathComponent("Pictures/LuminarNeoExportStaging", isDirectory: true)
    try files.createDirectory(at: root, withIntermediateDirectories: true)
    let id = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12))
    let base = "Luminar-" + id
    // Never quick-export, never type keys, never click Replace. Only the app's own single-photo save panel.
    guard w.children.contains(where: { $0.id == "PreviewImage" }),
      w.find(2, { $0.id == "MPTopBarActionControlsActionButton" }) == nil
    else { throw Failure("请先返回 Luminar 单图界面。") }
    try menu("File", "Main.Image.Export")
    let button: AX = try waitFor(9, "Luminar 尚未进入导出设置。") {
      w.find(2, { $0.id == "MPTopBarActionControlsActionButton" })
    }
    let rows = w.children
    let label = rows.filter { $0.role == "AXStaticText" }.map { $0.label }.joined(separator: " ")
    let full = rows.filter {
      $0.role == "AXGroup" && $0.children.contains(where: { $0.role == "AXScrollArea" })
    }.flatMap { $0.walk(7, 90) }
    let options = full.filter { $0.id == "chevron.up.chevron.down" }.map { $0.str("AXHelp") }
    let quality = full.first { $0.role == "AXSlider" }?.attr("AXValue") as? NSNumber
    guard label.range(of: #"(?:^|\D)1(?:\D|$)"#, options: .regularExpression) != nil,
      label.contains("导出") || label.lowercased().contains("export"),
      options.contains("JPEG") || options.contains("JPG"),
      options.contains("原始") || options.contains("Original")
    else {
      throw Failure("未确认单张原始尺寸 JPEG，停在导出设置。\(label) \(options)")
    }
    _ = try window(photo)
    try button.press()
    let panel: AX = try waitFor(10, "未检测到系统保存面板。") { panelForSave() }
    let direct = panel.children.flatMap { $0.role == "AXSplitGroup" ? $0.children : [$0] }
    func field(_ name: String) -> AX? { direct.first { $0.id == name } ?? panel.byID(name) }
    guard let path = field("where popup"), let name = field("saveAsNameTextField"),
      let ok = field("OKButton")
    else { throw Failure("系统保存面板控件不可用。") }
    guard path.value == root.lastPathComponent else {
      throw Failure("当前目标是 \(path.value)。为避免误存，已停在保存面板。请选择 \(root.path) 并保存。")
    }
    try name.write(base as NSString)
    nap(0.22)
    guard
      name.value == base
        || [base.lowercased() + ".jpg", base.lowercased() + ".jpeg"].contains(
          name.value.lowercased()),
      path.value == root.lastPathComponent,
      main?.title == photo, panelForSave() != nil,
      try !files.contentsOfDirectory(atPath: root.path).contains(where: { $0.hasPrefix(base) })
    else { throw Failure("文件名或目标发生变化，未确认存储。") }
    try ok.press()
    return try waitFor(95, "Luminar 正在处理或未写出文件。请在 \(root.path) 核对 \(base)，勿直接重复导出。") {
      guard
        let name = try files.contentsOfDirectory(atPath: root.path).first(where: {
          [base.lowercased() + ".jpg", base.lowercased() + ".jpeg"].contains($0.lowercased())
        })
      else { return nil }
      let url = root.appendingPathComponent(name)
      guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
        CGImageSourceGetStatus(source) == .statusComplete,
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? Obj,
        let width = props[kCGImagePropertyPixelWidth as String] as? Int,
        let height = props[kCGImagePropertyPixelHeight as String] as? Int
      else { return nil }
      let handle = try FileHandle(forReadingFrom: url)
      defer { try? handle.close() }
      let size = try handle.seekToEnd()
      guard size > 20 else { return nil }
      try handle.seek(toOffset: size - 2)
      guard try handle.read(upToCount: 2) == Data([0xff, 0xd9]) else { return nil }
      nap(1.1)
      let settled = try files.attributesOfItem(atPath: url.path)[.size] as? NSNumber
      guard settled?.uint64Value == size else { return nil }
      var row: Obj = [
        "photo": photo, "path": url.path, "bytes": size, "width": width, "height": height,
        "options": options, "format": "JPEG",
      ]
      row["quality"] = quality
      return row
    }
  }
}
