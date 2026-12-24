import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private static func findCliFlag(_ flag: String) -> String? {
    let args = ProcessInfo.processInfo.arguments
    let prefix = flag + "="
    for i in 1..<args.count {
      if args[i] == flag && i + 1 < args.count {
        return args[i + 1]
      }
      if args[i].hasPrefix(prefix) {
        return String(args[i].dropFirst(prefix.count))
      }
    }
    return nil
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    if let customTitle = MainFlutterWindow.findCliFlag("--title"), !customTitle.isEmpty {
      self.title = customTitle
    }
    if let customIconPath = MainFlutterWindow.findCliFlag("--icon"),
       !customIconPath.isEmpty,
       let iconImg = NSImage(contentsOfFile: customIconPath) {
      NSApplication.shared.applicationIconImage = iconImg
    }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
