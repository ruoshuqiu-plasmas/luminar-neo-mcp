import AppKit
import Foundation

// Only named Luminar tools. The public interface never receives AX keys or events.
let tools: [String: String] = [
  "develop": "DefaultEffects", "enhance": "AIEnhanceAdjustmentLayer",
  "structure": "AIStructureEffect",
  "color": "ExtendedColorAdjustmentLayer", "details": "DetailsEnhancerAdjustmentLayer",
  "denoise": "DenoiseLaplacianEffect", "vignette": "VignetteAdjustmentLayer",
  "landscape": "LandscapeEnhancerAdjustmentLayer", "twilight": "BlueHourEffect",
  "water": "WaterAIEffect",
  "atmosphere": "AIFogEffect", "glow": "GlowOrtonAdjustmentLayer",
  "grain": "GrainNewAdjustmentLayer",
  "contrast": "ProContrastAdjustmentLayer", "harmony": "ColorEnhancerAdjustmentLayer",
  "toning": "ColorToningAdjustmentLayer", "matte": "FadeEffect",
  "mystical": "ImageRadianceAdjustmentLayer",
  "dramatic": "ComplexBleachAdjustmentLayer", "depth": "DepthVolumeEffect",
  "magic_light": "MagicLightsEffect",
  "portrait": "FaceEnhancer_vn0_EffectNew", "skin": "SkinSmoothEffect", "bokeh": "AIBokehNewEffect",
  "studio": "AIFaceDepthEffect", "high_key": "HighKeyAdjustmentLayer", "bw": "BWChannels_v1_Effect",
]
let aliases = [
  "MIPLDehazeEffect.Amount": "dehaze", "MIPLWarmSkylight_v1_Effect.Amount": "golden_hour",
  "MIPLFoliageEnhanceEffect.Amount": "foliage", "MIPLFoliageEnhanceEffect.Shift": "foliage_hue",
  "MIPLDevelopCommonEffectID.Temperature": "temperature", "MIPLDevelopCommonEffectID.Tint": "tint",
  "MIPLSaturationEffect.Saturation": "saturation", "MIPLVibranceEffect.Vibrance": "vibrance",
  "MIPLDevelopCommonEffectID.Shadows": "shadows",
  "MIPLDevelopCommonEffectID.Highlights": "highlights",
  "MIPLDevelopCommonEffectID.Exposure": "exposure",
  "MIPLDevelopCommonEffectID.Contrast": "contrast", "MIPLDynamicContrastEffect.Boost": "accent",
  "MIPLSkyEnhancerEffect.Amount": "sky", "MIPLAIStructureEffect.Amount": "amount",
  "MIPLAIStructureEffect.Boost": "boost",
]

let localized: [String: String] = [
  "开发": "develop", "开发 RAW": "develop", "增强": "enhance", "结构ᴬᴵ": "structure", "颜色": "color",
  "风景": "landscape", "消除噪点": "denoise", "晕影": "vignette", "详细信息": "details", "氛围": "atmosphere",
  "超强对比": "contrast", "色彩和谐": "harmony", "调色": "toning", "脸ᴬᴵ": "portrait", "皮肤ᴬᴵ": "skin",
  "散景 ᴬᴵ": "bokeh", "暮色增强 ᴬᴵ": "twilight", "水景增强 ᴬᴵ": "water", "辉光": "glow", "胶片颗粒": "grain",
  "摄影棚光线": "studio", "高色调": "high_key", "魔光 ᴬᴵ": "magic_light", "戏剧化": "dramatic", "亚光": "matte",
  "神秘": "mystical", "黑白": "bw", "光深": "depth",
]
func headerTool(_ header: AX) -> String? {
  guard let key = header.children.first?.id else { return nil }
  if let match = tools.first(where: { "EditExpandButton_" + $0.value == key })?.key { return match }
  if key.hasSuffix(".ExpandButton") || key.hasPrefix("EditExpandButton_") {
    let title = header.children.first { $0.role == "AXStaticText" }?.value ?? ""
    return localized[title] ?? key
  }
  return nil
}
struct Param {
  let outer: AX, control: AX, key: String, code: String
  var caption: String {
    outer.byID("Title." + code)?.value ?? outer.find { $0.role == "AXStaticText" }?.value ?? ""
  }
  var raw: Double? { (control.attr("AXValue") as? NSNumber)?.doubleValue }
  var info: Obj {
    var row: Obj = [
      "key": key, "native": code, "title": caption, "enabled": control.enabled && outer.enabled,
      "canSet": control.writable(),
    ]
    row["value"] = raw
    row["min"] = control.attr("AXMinValue")
    row["max"] = control.attr("AXMaxValue")
    return row
  }
}
extension Neo {
  func tab(_ name: String, _ photo: String) throws -> AX {
    let w = try window(photo)
    guard
      let t = w.children.reversed().lazy.compactMap({ a in
        a.role == "AXGroup"
          ? a.children.first(where: { $0.id == "NavigationPanel.Tab." + name }) : nil
      }).first
    else { throw Failure("找不到 \(name)；请在 Luminar 打开单张照片。") }
    if !t.selected {
      try t.press()
      nap(0.45)
    }
    return try window(photo)
  }
  func pane(_ photo: String, _ tool: String, _ existing: Bool = false) throws -> (AX, AX) {
    guard let suffix = tools[tool] else { throw Failure("未知面板 \(tool)") }
    let key = "EditExpandButton_" + suffix
    let w = try window(photo)
    let area = try waitFor(3, "工具列表未出现。请打开单图模式。") {
      w.children.first { $0.id == (existing ? "_NS:88" : "NSCollectionView.GroupedEditList") }
    }
    for section in area.children.first?.children ?? [] {
      for item in section.children {
        guard let header = item.children.first else { continue }
        if let button = header.children.first, button.id == key || headerTool(header) == tool {
          return (item, button)
        }
      }
    }
    throw Failure("没有此面板 \(tool)，请核对当前图片类型、版本和可用的工具。")
  }
  func params(_ area: AX) -> [Param] {
    var result: [Param] = []
    for a in area.children
    where a.role == "AXSlider" && a.id.hasPrefix("Slider.") && !a.id.hasSuffix(".Slider") {
      let code = String(a.id.dropFirst(7))
      let control = a.byID(a.id + ".Slider") ?? a
      result.append(Param(outer: a, control: control, key: aliases[code] ?? code, code: code))
    }
    return result
  }
  func openPanel(_ photo: String, _ tool: String, _ section: String = "", _ existing: Bool = false)
    throws -> AX
  {
    _ = try tab(existing ? "Edits" : "Tools", photo)
    var (area, a) = try pane(photo, tool, existing)
    if area.children.count < 2 {
      var issue: Error?
      do { try a.press() } catch { issue = error }
      nap(0.55)
      (area, a) = try pane(photo, tool, existing)
      if area.children.count < 2, let e = issue { throw e }
    }
    guard area.children.count > 1 else { throw Failure("工具未展开，当前照片可能不支持此工具。") }
    if !section.isEmpty {
      let sub = area.children
      guard let i = sub.firstIndex(where: { $0.id == "AdvancedSlider.NSButton." + section }), i >= 2
      else { throw Failure("此面板无该分组") }
      let next = i + 1 < sub.count ? sub[i + 1] : nil
      if next?.role == "AXImage" || next?.id.hasPrefix("ButtonTabsItem_") == true || next == nil {
        try sub[i].press()
        nap(0.3)
        (area, a) = try pane(photo, tool, existing)
      }
    }
    if let button = area.children.first(where: { $0.id == "ButtonTabsItem_Adjustments" }),
      area.children.contains(where: { $0.id == "ButtonTabsItem_Masking" && $0.selected })
    {
      try button.press()
      nap(0.35)
      (area, a) = try pane(photo, tool, existing)
    }
    _ = try window(photo)
    return area
  }
  func inspect(_ photo: String, _ tool: String, _ section: String, _ existing: Bool = false) throws
    -> Obj
  {
    let area = try openPanel(photo, tool, section, existing)
    let buttons = area.children.map { $0.id }.filter { $0.hasPrefix("AdvancedSlider.NSButton.") }
      .map { String($0.dropFirst("AdvancedSlider.NSButton.".count)) }
    return [
      "photo": photo, "tool": tool, "parameters": params(area).map { $0.info }, "sections": buttons,
      "masking": area.byID("ButtonTabsItem_Masking") != nil,
    ]
  }
  func edits(_ photo: String) throws -> Obj {
    let w = try tab("Edits", photo)
    guard let e = w.children.first(where: { $0.id == "_NS:88" }), let list = e.children.first else {
      throw Failure("请检查编辑列表，未读到容器。")
    }
    var rows: [Obj] = []
    for section in list.children {
      for item in section.children {
        guard let header = item.children.first, let tool = headerTool(header) else { continue }
        let title = header.children.first { $0.role == "AXStaticText" }?.value ?? ""
        var itemRow: Obj = ["tool": tool, "label": title]
        if item.children.count > 1 { itemRow["visible"] = params(item).map { $0.info } }
        rows.append(itemRow)
      }
    }
    return ["photo": photo, "stack": rows]
  }
  func finish(_ photo: String) throws -> Obj {
    let w = try tab("Edits", photo)
    guard let e = w.children.first(where: { $0.id == "_NS:88" }), let list = e.children.first else {
      throw Failure("尚未打开编辑列表。")
    }
    for section in list.children {
      for item in section.children where item.children.count > 1 {
        guard let header = item.children.first, headerTool(header) != nil,
          let button = header.children.first
        else { continue }
        try? button.press()
        nap(0.5)
        _ = try window(photo)
        break
      }
    }
    let result = try edits(photo)
    if let stack = result["stack"] as? [Obj],
      stack.dropFirst().contains(where: { $0["visible"] != nil })
    {
      throw Failure("较早的工具仍处于预览模式，请先关闭该工具并核对完整效果。")
    }
    return result
  }
  func masking(_ args: Obj) throws -> Obj {
    let photo = s(args, "photo")
    let tool = s(args, "tool")
    let existing = b(args, "existing")
    let item = try openPanel(photo, tool, s(args, "section"), existing)
    guard let mask = item.children.first(where: { $0.id == "ButtonTabsItem_Masking" }), mask.enabled
    else { throw Failure("该工具没有可用的遮罩选项。") }
    try mask.press()
    nap(0.5)
    let (panel, _) = try pane(photo, tool, existing)
    let choices = panel.walk(6, 160).filter {
      ["AXStaticText", "AXButton", "AXRadioButton"].contains($0.role)
    }.map { $0.label }.filter { !$0.isEmpty }
    return ["photo": photo, "tool": tool, "controls": choices, "brushApplied": false]
  }
  func editScope(_ args: Obj) throws -> String {
    let photo = s(args, "photo")
    _ = try window(photo)
    let local =
      photo.range(of: "^Neo-[A-F0-9]{8}-", options: .regularExpression) != nil
      && photo == shortName(photo)
      && files.fileExists(atPath: pictures.appendingPathComponent("Inputs/" + photo).path)
    guard local || b(args, "edit_in_place") else {
      throw Failure("默认只编辑工作副本。请先准备副本，或在明确要编辑当前版本时传 edit_in_place=true。")
    }
    return photo
  }
  func adjust(_ args: Obj) throws -> Obj {
    let photo = try editScope(args)
    let tool = s(args, "tool")
    guard let values = args["values"] as? Obj, !values.isEmpty else { throw Failure("请提供参数。") }
    let area = try openPanel(photo, tool, s(args, "section"), b(args, "existing"))
    let pp = params(area)
    var plan: [(Param, Double)] = []
    for name in values.keys.sorted() {
      let hits = pp.filter { $0.key == name || $0.code == name }
      guard hits.count == 1, let p = hits.first, p.control.enabled, p.outer.enabled,
        p.control.writable(), let v = values[name] as? NSNumber,
        CFGetTypeID(v) != CFBooleanGetTypeID(), v.doubleValue.isFinite
      else { throw Failure("不可写或未知参数 \(name)，请先 inspect。") }
      guard let low = (p.control.attr("AXMinValue") as? NSNumber)?.doubleValue,
        let high = (p.control.attr("AXMaxValue") as? NSNumber)?.doubleValue
      else { throw Failure("无法确认滑块范围。") }
      guard v.doubleValue >= low, v.doubleValue <= high else {
        throw Failure("\(name) 超出 \(low) ... \(high) 范围")
      }
      guard !plan.contains(where: { $0.0.code == p.code }) else { throw Failure("请避免同一滑块重复赋值。") }
      plan.append((p, v.doubleValue))
    }
    var changes: [Obj] = []
    for (p, v) in plan {
      _ = try window(photo)
      let previous = p.info
      do { try p.control.write(NSNumber(value: v)) } catch {
        throw Failure("\(error)；已完成 \(json(changes))")
      }
      nap(0.34)
      let next = p.info
      guard let read = p.raw, abs(read - v) < 0.0051 else {
        throw Failure("参数 \(p.key) 读回不符，已停止。已有更改 \(json(changes))，\(json(next))")
      }
      changes.append(["before": previous, "after": next])
    }
    return ["photo": photo, "tool": tool, "changes": changes]
  }
}
