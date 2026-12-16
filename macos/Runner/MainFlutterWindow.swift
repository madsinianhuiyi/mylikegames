import Cocoa
import GameController
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var downloadPage: DownloadPage?
  private var cue: NSSound?
  private var desktop: FlutterMethodChannel?

  private func pad(_ pad: GCExtendedGamepad) -> Int {
    var value = 0
    let directions = pad.dpad
    let stick = pad.leftThumbstick
    if directions.up.isPressed || stick.yAxis.value > 0.5 { value |= 16 }
    if directions.down.isPressed || stick.yAxis.value < -0.5 { value |= 32 }
    if directions.left.isPressed || stick.xAxis.value < -0.5 { value |= 64 }
    if directions.right.isPressed || stick.xAxis.value > 0.5 { value |= 128 }
    if pad.buttonA.isPressed { value |= 256 }
    if pad.buttonB.isPressed { value |= 1 }
    if pad.buttonX.isPressed { value |= 512 }
    if pad.buttonY.isPressed { value |= 1024 }
    if pad.leftShoulder.isPressed { value |= 4 }
    if pad.rightShoulder.isPressed { value |= 2048 }
    if #available(macOS 10.15, *) {
      if pad.buttonMenu.isPressed { value |= 8 }
      if pad.buttonOptions?.isPressed == true { value |= 4 }
    }
    return value
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    title = "星火游戏厅"
    contentMinSize = NSSize(width: 360, height: 300)
    let visible = screen?.visibleFrame.size ?? NSSize(width: 1280, height: 800)
    setContentSize(NSSize(width: min(1180, visible.width * 0.9), height: min(780, visible.height * 0.88)))
    center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    desktop = FlutterMethodChannel(name: "stararcade/desktop", binaryMessenger: flutterViewController.engine.binaryMessenger)
    desktop?.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(nil); return }
      switch call.method {
      case "downloadPage":
        guard self.downloadPage == nil, let args = call.arguments as? [String:String],
              let page = DownloadPage(args) else { result(false); return }
        self.downloadPage = page
        page.show(over: self) { [weak self] success, message in
          self?.downloadPage = nil
          if let message = message {
            result(FlutterError(code: "SOURCE", message: message, details: nil))
          } else { result(success) }
        }
      case "steamGame":
        guard let args = call.arguments as? [String: Any],
              let action = args["action"] as? String,
              action == "install" || action == "run",
              let app = args["app"] as? Int, app > 0,
              let url = URL(string: "steam://\(action)/\(app)") else {
          result(false)
          return
        }
        result(NSWorkspace.shared.open(url))
      case "openSource":
        guard let text = call.arguments as? String, let url = URL(string: text),
              url.scheme == "https", let host = url.host,
              host == "github.com" || host == "www.mamedev.org" || host.hasSuffix(".itch.io")
                || host == "store.steampowered.com" && url.path.hasPrefix("/app/")
        else { result(false); return }
        result(NSWorkspace.shared.open(url))
      case "cue":
        if self.cue == nil, let wav = call.arguments as? FlutterStandardTypedData {
          self.cue = NSSound(data: wav.data)
        }
        self.cue?.stop()
        self.cue?.play()
        result(nil)
      case "fullscreen":
        let enabled = call.arguments as? Bool ?? false
        if self.styleMask.contains(.fullScreen) != enabled { self.toggleFullScreen(nil) }
        result(enabled)
      case "pads":
        var value = 0
        for (index, pad) in GCController.controllers().compactMap({ $0.extendedGamepad }).prefix(2).enumerated() {
          value |= self.pad(pad) << (16 * index)
        }
        result(value)
      default: result(FlutterMethodNotImplemented)
      }
    }
    super.awakeFromNib()
  }
}
