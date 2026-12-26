import AppKit
import Darwin
import Foundation

func message(_ x: Obj) -> [Obj] { [["type": "text", "text": json(x)]] }
func picture(_ base64: String) -> Obj {
  ["type": "image", "mimeType": "image/jpeg", "data": base64]
}

func call(_ name: String, _ args: Obj) throws -> [Obj] {
  guard let entry = registry.first(where: { s($0, "name") == name }),
    let schema = entry["inputSchema"] as? Obj
  else { throw Failure("Unknown tool \(name)") }
  try validate(args, schema)
  if name == "luminar_status" && (!AXIsProcessTrusted() || activeApp() == nil) {
    return message([
      "running": activeApp() != nil, "accessibility": AXIsProcessTrusted(),
      "capture": CGPreflightScreenCaptureAccess(), "bundle": bundleID, "app": appPath.path,
    ])
  }
  let token = ProcessInfo.processInfo.beginActivity(
    options: [.userInitiatedAllowingIdleSystemSleep], reason: "Processing one Luminar MCP request")
  defer { ProcessInfo.processInfo.endActivity(token) }
  // Different Codex sessions must not drive the same UI simultaneously.
  let lockFile = files.temporaryDirectory.appendingPathComponent(
    "com.local.luminarneo-mcp-\(getuid()).lock")
  let fd = open(lockFile.path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
  guard fd >= 0 else { throw Failure("无法打开并发锁。") }
  defer { close(fd) }
  guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { throw Failure("另一个 Luminar MCP 操作尚未完成。") }
  if name == "luminar_prepare_copy" { return message(try prepare(s(args, "path"))) }
  let n = try Neo()
  let photo = s(args, "photo")
  if name == "luminar_status" {
    var status = n.status()
    status["running"] = true
    if !n.photo.isEmpty { status["filmstrip"] = n.copies(n.photo) }
    return message(status)
  }
  _ = try n.window(photo)
  switch name {
  case "luminar_finish": return message(try n.finish(photo))
  case "luminar_export":
    let finished = try n.finish(photo)
    var result = try n.exportPhoto(args)
    result["edits"] = finished["stack"]
    return message(result)
  case "luminar_virtual_copy":
    let previous = n.copies(photo)
    guard let old = previous["matches"] as? Int, old > 0 else {
      throw Failure("未在胶卷条中识别出当前照片。未执行。请显示胶卷条。")
    }
    _ = try n.window(photo)
    try n.menu("Image", "Main.Image.Flip.CreateVirtualCopy")
    nap(0.9)
    let updated = n.copies(photo)
    let verified = (updated["matches"] as? Int ?? 0) > old
    return message([
      "photo": photo, "active": n.photo, "copiesBefore": previous, "copiesAfter": updated,
      "added": verified, "note": "同名版本共享窗口标题。请用胶卷条确认当前版本；如 added=false 请勿自动重复。",
    ])
  case "luminar_undo":
    _ = try n.editScope(args)
    try n.menu("Edit", "Main.Edit.Undo")
    return message([
      "photo": n.photo, "requested": true, "note": "已触发单次原生撤销，请用 edits 和 preview 核验。",
    ])
  case "luminar_preview": return [picture(try n.preview(photo))]
  case "luminar_compare":
    let original = try beforePreview(photo)
    let live = try n.preview(photo)
    return [
      ["type": "text", "text": "工作文件原图"], picture(original),
      ["type": "text", "text": "Luminar 当前画面（当前缩放比例）"], picture(live),
    ]
  case "luminar_inspect":
    return message(try n.inspect(photo, s(args, "tool"), s(args, "section"), b(args, "existing")))
  case "luminar_masking": return message(try n.masking(args))
  case "luminar_adjust": return message(try n.adjust(args))
  case "luminar_edits": return message(try n.edits(photo))
  case "luminar_recipe":
    guard let steps = args["steps"] as? [Obj] else { throw Failure("缺少 steps") }
    var changes: [Obj] = []
    do {
      for var step in steps {
        step["photo"] = photo
        step["edit_in_place"] = b(args, "edit_in_place")
        changes.append(try n.adjust(step))
      }
      return message(["applied": changes, "final": try n.finish(photo)])
    } catch {
      throw Failure(
        "\(error)；停止执行。已完成 \(changes.count)/\(steps.count) 组，先核对当前画面，避免重复应用。\(json(changes))")
    }
  default: throw Failure("No handler")
  }
}
func handle(_ line: String) -> String? {
  let invalid: Obj = [
    "jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"] as Obj,
  ]
  guard let o = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? Obj else {
    return json(invalid)
  }
  let method = s(o, "method")
  guard let id = o["id"] else { return nil }
  var reply: Obj = ["jsonrpc": "2.0", "id": id]
  let args = o["params"] as? Obj ?? [:]
  switch method {
  case "initialize":
    let supported = ["2024-11-05", "2025-03-26", "2025-06-18", "2025-11-25"]
    let v = s(args, "protocolVersion")
    reply["result"] =
      [
        "protocolVersion": supported.contains(v) ? v : "2025-11-25",
        "capabilities": ["tools": ["listChanged": false]],
        "serverInfo": ["name": "luminar_neo", "version": version], "instructions": guidance,
      ] as Obj
  case "ping": reply["result"] = Obj()
  case "tools/list": reply["result"] = ["tools": registry]
  case "tools/call":
    do {
      let data = try call(s(args, "name"), args["arguments"] as? Obj ?? [:])
      reply["result"] = ["content": data, "isError": false] as Obj
    } catch {
      reply["result"] =
        ["isError": true, "content": [["type": "text", "text": String(describing: error)]]] as Obj
    }
  default: reply["error"] = ["code": -32601, "message": "Method not found"] as Obj
  }
  return json(reply)
}
signal(SIGPIPE, SIG_IGN)
while let line = readLine() {
  autoreleasepool {
    if let result = handle(line) {
      print(result)
      fflush(stdout)
    }
  }
}
