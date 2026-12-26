import Foundation

let version = "1.0.0"
private func field(_ type: String, _ description: String) -> Obj {
  ["type": type, "description": description]
}
private func describe(
  _ name: String, _ desc: String, _ props: Obj = [:], _ required: [String] = [], read: Bool = false
) -> Obj {
  let schema: Obj = [
    "type": "object", "properties": props, "required": required, "additionalProperties": false,
  ]
  let hints: Obj = [
    "readOnlyHint": read, "destructiveHint": !read && ["adjust", "recipe", "undo"].contains(name),
    "openWorldHint": false,
  ]
  return [
    "name": "luminar_" + name, "description": desc, "inputSchema": schema, "annotations": hints,
  ]
}
let guidance = """
  Control the Mac App Store Luminar Neo on this Mac. Handle the user's natural language yourself. Do not invoke Luminar's chat. First use luminar_status. For a new file prefer luminar_prepare_copy. For a photo already open, use a verified virtual copy or get the user's intent to edit that version. Pass the exact photo returned by the app. The app is stateful and virtual versions may share a filename. Only operate one image at a time. Inspect the Edits stack before adding tools. Use existing=true for fine tuning. After changes, use luminar_finish, check luminar_compare/preview after rendering and export when requested. If a step errors, inspect existing edits before retrying. Never replay a partial recipe blindly. New JPEG exports use the Mac's original-size JPEG preset and a fresh name.
  """
let registry: [Obj] = {
  let p = field(
    "string",
    "Exact main window photo filename including extension, from luminar_status or luminar_prepare_copy."
  )
  let panel: Obj = [
    "type": "string", "enum": tools.keys.sorted(),
    "description":
      "Native Luminar panel. Availability depends on photo, edition and detected content.",
  ]
  let sec = field("string", "Optional exact group from inspect, e.g. Color or Light in develop.")
  let existing = field(
    "boolean",
    "true to change the topmost matching Edits entry. false opens Tools and may add another entry. Defaults to false."
  )
  let inplace = field(
    "boolean",
    "Required only outside MCP working copies. Set true only to edit the active version the user chose. Never infer which of two same-named versions is active."
  )
  let values: Obj = [
    "type": "object", "additionalProperties": ["type": "number"], "minProperties": 1,
    "maxProperties": 24,
    "description":
      "Absolute numbers keyed by inspect keys. develop: exposure (EV), contrast, shadows, highlights; Color: tint, temperature, vibrance, saturation. enhance: accent, sky. structure: amount, boost. landscape: dehaze, golden_hour, foliage. Query live limits first.",
  ]
  let stepProps: Obj = ["tool": panel, "section": sec, "existing": existing, "values": values]
  let step: Obj = [
    "type": "object", "properties": stepProps, "required": ["tool", "values"],
    "additionalProperties": false,
  ]
  let steps: Obj = [
    "type": "array", "items": step, "minItems": 1, "maxItems": 6,
    "description":
      "Apply in order on one copy. For multiple files prepare each one separately and call recipe once per copy.",
  ]
  let one: Obj = ["photo": p]
  let inspect: Obj = ["photo": p, "tool": panel, "section": sec, "existing": existing]
  let change: Obj = [
    "photo": p, "tool": panel, "section": sec, "existing": existing, "edit_in_place": inplace,
    "values": values,
  ]
  return [
    describe(
      "status",
      "Read Luminar Neo version, current photo name, active tab, permission and window state. Call first.",
      read: true),
    describe(
      "prepare_copy",
      "Copy a local or mounted NAS photo into Pictures/Luminar MCP/Inputs with a fresh name and open only that copy in Luminar. Does not write to the source. Creates a library entry.",
      ["path": field("string", "Absolute path of a regular camera or image file.")], ["path"]),
    describe(
      "virtual_copy",
      "Invoke Luminar’s native virtual copy on the active single photo. Reports the count of visible matching filmstrip cells before and after. Check confirmation before editing. Do not retry blindly.",
      one, ["photo"]),
    describe(
      "preview",
      "Capture only the image rectangle inside the matching Luminar window at its current zoom, as JPEG. Keep the main window visible.",
      one, ["photo"], read: true),
    describe(
      "compare",
      "Return the unedited working file thumbnail followed by the current Luminar photo preview. For prepare_copy outputs. Finalize panels before judging.",
      one, ["photo"], read: true),
    describe(
      "edits",
      "Show the Edits tab and read the native stack, newest first. Expanded entries include visible values. Use finish to close an earlier step.",
      one, ["photo"]),
    describe(
      "inspect",
      "Open a native panel and return the slider keys, actual values, limits, availability, groups and masking support. existing=true opens an already applied tool.",
      inspect, ["photo", "tool"]),
    describe(
      "adjust",
      "Write one native panel with immediate numeric readback. Existing=false may add a panel. A failure can leave partial edits. Record the before/after values.",
      change, ["photo", "tool", "values"]),
    describe(
      "recipe",
      "Replay 1–6 ordered adjustments on a single named photo. Stops on error and reports progress. Does not overwrite source files. Ends with a closed Edits stack.",
      ["photo": p, "edit_in_place": inplace, "steps": steps], ["photo", "steps"]),
    describe(
      "masking",
      "Open the masking tab of an available tool and list controls for local editing. Does not paint, remove or automatically create a mask. Complete or cancel any brush work before adjusting.",
      inspect, ["photo", "tool"]),
    describe(
      "finish",
      "Close expanded edits, restoring the effects of later steps before preview/export. Returns the tool stack.",
      one, ["photo"]),
    describe(
      "undo",
      "Ask Luminar to undo exactly one native step on the named active photo. Only immediately after a change. Verify via preview and edits. A multi-value adjustment may take several native steps.",
      ["photo": p, "edit_in_place": inplace], ["photo"]),
    describe(
      "export",
      "Finish editing and export ONE full-resolution JPEG through Luminar's Save panel in Pictures/LuminarNeoExportStaging. Checks the JPEG file and returns actual path and dimensions. Never overwrites. If the active preset/location differs, leaves the panel for review.",
      one, ["photo"]),
  ]
}()
func validate(_ input: Obj, _ schema: Obj) throws {
  let allowed = schema["properties"] as? Obj ?? [:]
  let needed = schema["required"] as? [String] ?? []
  guard needed.allSatisfy({ input[$0] != nil }), Set(input.keys).isSubset(of: Set(allowed.keys))
  else { throw Failure("参数名无效或缺失，必填 \(needed)；可用 \(allowed.keys.sorted())。") }
  for (key, value) in input {
    guard let typed = allowed[key] as? Obj else { throw Failure("未知参数 \(key)") }
    let bad = Failure("无效的 \(key)")
    switch s(typed, "type") {
    case "string":
      guard let str = value as? String, !str.isEmpty, str.count <= 4096, !str.contains("\0") else {
        throw bad
      }
      if let list = typed["enum"] as? [String], !list.contains(str) { throw bad }
    case "boolean":
      guard let v = value as? NSNumber, CFGetTypeID(v) == CFBooleanGetTypeID() else { throw bad }
    case "array":
      guard let steps = value as? [Obj], (1...6).contains(steps.count),
        let child = typed["items"] as? Obj
      else { throw bad }
      for step in steps { try validate(step, child) }
    case "object":
      guard let map = value as? Obj, (1...24).contains(map.count) else { throw bad }
      for (k, v) in map {
        guard k.count <= 160, let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
          n.doubleValue.isFinite
        else { throw bad }
      }
    default: throw bad
    }
  }
}
