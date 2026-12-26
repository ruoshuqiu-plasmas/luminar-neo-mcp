import AppKit
import Foundation
import ImageIO
import ScreenCaptureKit
import UniformTypeIdentifiers

extension Neo {
  // Capture only this application's exact window, then crop to the photo's accessibility frame.
  func preview(_ photo: String) throws -> String {
    _ = NSApplication.shared
    _ = NSScreen.screens
    let win = try window(photo)
    guard CGPreflightScreenCaptureAccess() else { throw Failure("当前宿主没有屏幕录制权限。") }
    guard let img = win.children.first(where: { $0.id == "PreviewImage" }) else {
      throw Failure("请打开单图模式。")
    }
    let rect = win.box
    let frame = rect.intersection(img.box)
    guard frame.width > 30, frame.height > 30 else { throw Failure("预览范围不可用。") }
    var done = false
    var msg = "无法读取预览"
    var out: CGImage?
    let pid = app.processIdentifier
    SCShareableContent.getExcludingDesktopWindows(true, onScreenWindowsOnly: true) { content, err in
      guard
        let sc = content?.windows.first(where: {
          $0.owningApplication?.processID == pid && $0.title == photo && $0.windowLayer == 0
        })
      else {
        DispatchQueue.main.async {
          msg = err?.localizedDescription ?? "请显示当前 Luminar 窗口。"
          done = true
        }
        return
      }
      let filter = SCContentFilter(desktopIndependentWindow: sc)
      let conf = SCStreamConfiguration()
      let ratio = min(2.0, 1440 / max(frame.width, frame.height))
      conf.width = Int(rect.width * ratio)
      conf.height = Int(rect.height * ratio)
      conf.showsCursor = false
      conf.ignoreShadowsSingleWindow = true
      conf.colorSpaceName = CGColorSpace.sRGB
      SCScreenshotManager.captureImage(contentFilter: filter, configuration: conf) { image, err in
        DispatchQueue.main.async {
          if let image = image {
            let sx = Double(image.width) / rect.width
            let sy = Double(image.height) / rect.height
            out = image.cropping(
              to: CGRect(
                x: (frame.minX - rect.minX) * sx, y: (frame.minY - rect.minY) * sy,
                width: frame.width * sx, height: frame.height * sy
              ).integral)
          }
          if let err = err { msg = err.localizedDescription }
          done = true
        }
      }
    }
    _ = try waitFor(9, "预览等待超时") { done ? true : nil }
    _ = try window(photo)
    guard let image = out else { throw Failure(msg) }
    let data = NSMutableData()
    guard let d = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
    else { throw Failure("JPEG 预览编码器不可用。") }
    CGImageDestinationAddImage(
      d, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
    guard CGImageDestinationFinalize(d) else { throw Failure("预览编码失败") }
    return (data as Data).base64EncodedString()
  }
}

func beforePreview(_ photo: String) throws -> String {
  let base = pictures.appendingPathComponent("Inputs", isDirectory: true)
  let url = base.appendingPathComponent(photo)
  guard photo == shortName(photo),
    photo.range(of: "^Neo-[A-F0-9]{8}-", options: .regularExpression) != nil,
    url.resolvingSymlinksInPath().deletingLastPathComponent() == base.resolvingSymlinksInPath(),
    let source = CGImageSourceCreateWithURL(url as CFURL, nil)
  else { throw Failure("仅对 MCP 创建的独立文件提供原图对照。") }
  let opts =
    [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1440,
    ] as CFDictionary
  let data = NSMutableData()
  guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, opts),
    let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
  else { throw Failure("生成原图预览失败。") }
  CGImageDestinationAddImage(
    dest, thumb, [kCGImageDestinationLossyCompressionQuality: 0.90] as CFDictionary)
  guard CGImageDestinationFinalize(dest) else { throw Failure("原图预览编码失败。") }
  return (data as Data).base64EncodedString()
}
