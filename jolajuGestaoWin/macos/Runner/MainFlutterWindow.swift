import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  /// Tamanho mínimo da área útil: cabe em portáteis de 1280×720 / 1366×768
  /// já com a barra de menus e a Dock. Manter igual ao Windows (win32_window.cpp).
  static let minimumContentSize = NSSize(width: 1024, height: 640)

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    var windowFrame = self.frame
    self.contentViewController = flutterViewController

    let minimum = MainFlutterWindow.minimumContentSize
    self.contentMinSize = minimum
    let content = self.contentRect(forFrameRect: windowFrame)
    if content.width < minimum.width || content.height < minimum.height {
      windowFrame = self.frameRect(forContentRect: NSRect(
        origin: content.origin,
        size: NSSize(
          width: max(content.width, minimum.width),
          height: max(content.height, minimum.height))))
    }
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
