import AppKit
import ScreenCaptureKit
import UniformTypeIdentifiers

enum CaptureError: Error { case noDisplay, encode }

/// 마우스가 있는 화면을 찍어 임시 PNG로 저장한다. 비서 자신의 창은 빼고 찍는다.
func captureScreen(under point: NSPoint) async throws -> URL {
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    let screen = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
    guard let screen,
          let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
          let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.noDisplay }

    let mine = content.windows.filter { $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier }
    let filter = SCContentFilter(display: display, excludingWindows: mine)
    let config = SCStreamConfiguration()
    let px = screen.backingScaleFactor
    let scale = min(1, 1600 / (CGFloat(max(display.width, display.height)) * px)) // 긴 변 최대 1600px
    config.width = Int(CGFloat(display.width) * px * scale)
    config.height = Int(CGFloat(display.height) * px * scale)
    config.showsCursor = true

    let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("biseo-\(UUID().uuidString).png")
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw CaptureError.encode }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw CaptureError.encode }
    return url
}
