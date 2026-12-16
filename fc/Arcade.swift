import Cocoa
import SwiftUI

final class ArcadeAppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var player: Player?
    private var keyboard: Any?
    private var pending: URL?
    private let support: URL = {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("StarArcade", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }()
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.mainMenu = makeMenu()
        guard let resources = Bundle.main.resourceURL,
              let machine = try? Player(resources: resources, storage: support) else {
            showStartupError("游戏资源不完整，请重新打开桌面上的星火游戏厅.app。")
            return
        }
        player = machine
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 760),
                              styleMask: [.titled,.closable,.miniaturizable,.resizable], backing: .buffered, defer: false)
        window.title = "星火游戏厅"
        window.appearance = NSAppearance(named: .darkAqua)
        window.minSize = NSSize(width: 900, height: 650)
        window.contentView = NSHostingView(rootView: Console(player: machine, open: { [weak self] in self?.openPanel() }))
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
        keyboard = NSEvent.addLocalMonitorForEvents(matching: [.keyDown,.keyUp]) { [weak machine, weak window] event in
            guard let machine, window?.isKeyWindow == true, NSApp.modalWindow == nil,
                  machine.errorText == nil, !machine.inactive,
                  event.type == .keyUp || event.modifierFlags.intersection([.command, .control]).isEmpty else { return event }
            if event.keyCode != 53 && (window?.firstResponder is NSTextView || window?.firstResponder is NSTextField) { return event }
            return machine.key(event.keyCode, down: event.type == .keyDown, repeatKey: event.isARepeat) ? nil : event
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak machine] _ in machine?.background(true) }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak machine] _ in machine?.background(false) }
        NSApp.activate(ignoringOtherApps: true)
        let firstCartridge = pending
        pending = nil
        if let firstCartridge { machine.load(firstCartridge) }
        else { machine.showGames(true) }
    }
    func application(_ sender: NSApplication, open urls: [URL]) {
        guard let url = urls.first else { return }
        if let player { player.load(url) } else { pending = url }
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        do { try player?.save() } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "存档保存失败，仍要退出吗？"
            alert.addButton(withTitle: "取消")
            alert.addButton(withTitle: "退出")
            if alert.runModal() == .alertFirstButtonReturn { return .terminateCancel }
        }
        player?.close()
        if let keyboard { NSEvent.removeMonitor(keyboard); self.keyboard = nil }
        return .terminateNow
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    private func openPanel() {
        let dialog = NSOpenPanel()
        dialog.title = "打开 FC 卡带"
        dialog.prompt = "打开"
        dialog.allowedContentTypes = [.init(filenameExtension: "nes")!, .zip]
        dialog.allowsOtherFileTypes = false
        dialog.allowsMultipleSelection = false
        player?.background(true)
        let result = dialog.runModal()
        player?.background(false)
        if result == .OK, let url = dialog.url { player?.load(url) }
    }
    private func showStartupError(_ text: String) {
        let alert = NSAlert(); alert.messageText = "星火游戏厅"; alert.informativeText = text; alert.alertStyle = .critical; alert.runModal()
        NSApp.terminate(nil)
    }
    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        let app = NSMenuItem(); let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于星火游戏厅", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出星火游戏厅", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        app.submenu = appMenu; menu.addItem(app)
        let file = NSMenuItem(); let fileMenu = NSMenu(title: "文件")
        let open = NSMenuItem(title: "打开卡带…", action: #selector(openMenu), keyEquivalent: "o")
        open.target = self; fileMenu.addItem(open); file.submenu = fileMenu; menu.addItem(file)
        let view = NSMenuItem(); let viewMenu = NSMenu(title: "显示")
        let full = NSMenuItem(title: "进入全屏", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        full.keyEquivalentModifierMask = [.control,.command]; viewMenu.addItem(full); view.submenu = viewMenu; menu.addItem(view)
        return menu
    }
    @objc private func openMenu() { openPanel() }

    static func checkShelf() {
        let files = Bundle.main.resourceURL!
        let storage = FileManager.default.temporaryDirectory.appendingPathComponent("stararcade-check-" + UUID().uuidString)
        do {
            let player = try Player(resources: files, storage: storage, muted: true)
            let parts = CommandLine.arguments.dropFirst(2).compactMap { Int($0) }
            let shard = parts.first ?? 0, total = max(1, parts.last ?? 1)
            var tested = 0, visible = 0, failures = 0
            for (i, entry) in player.games.enumerated() where i % total == shard {
                player.showGames(true)
                player.loadGame(entry)
                guard player.errorText == nil, !player.gameShelf, player.game?.digest == entry.digest,
                      player.video.frame?.width == 256, player.video.frame?.height == 240 else {
                    throw Problem("载入失败 \(entry.file) \(player.errorText ?? "")")
                }
                tested += 1
                var seen = false
                for frame in 2...1800 {
                    fc_step(frame > 480 && frame % 150 < 5 ? 8 : 0, 0)
                    guard frame % 30 == 0, let pixels = fc_pixels() else { continue }
                    var edges = 0
                    for p in stride(from: 3, to: 256*240, by: 3) where pixels[p] != pixels[p-1] {
                        edges += 1
                        if edges > 12 { break }
                    }
                    if edges > 12 && fc_samples() > 0 { seen = true; break }
                }
                if seen { visible += 1 }
                else { print("未出画面 \(entry.file)") }
                if seen != entry.bootable { failures += 1; print("与目录不符 \(entry.file)") }
            }
            player.close()
            print("已载入 \(tested)，有画面和音频帧 \(visible)，与目录不符 \(failures)")
            exit(failures == 0 ? EXIT_SUCCESS : EXIT_FAILURE)
        } catch {
            fputs("FAIL: \(error.localizedDescription)\n", stderr)
            exit(EXIT_FAILURE)
        }
    }

    static func smokeTest() {
        let resources = Bundle.main.resourceURL!
        let storage = FileManager.default.temporaryDirectory.appendingPathComponent("stararcade-smoke-" + UUID().uuidString)
        do {
            let player = try Player(resources: resources, storage: storage, muted: true)
            player.load(player.demo)
            guard player.game?.bundled == true, fc_width() == 256, fc_height() == 240,
                  player.video.frame?.width == 256, player.video.frame?.height == 240,
                  let ram = fc_ram(), ram[0x29] == 1 else { throw Problem("试玩卡带或首屏渲染检查失败。") }
            player.start()
            for _ in 0..<5 { player.tick() }
            guard ram[0x29] == 0, ram[0x25] == 5 else { throw Problem("开始游戏检查失败。") }
            let previousX = ram[0x203]
            _ = player.key(2, down: true, repeatKey: false)
            for _ in 0..<24 { player.tick() }
            _ = player.key(2, down: false, repeatKey: false)
            guard ram[0x203] != previousX else { throw Problem("方向键检查失败。") }
            player.setCode("0025:08", true)
            player.setCode("0027:09", true)
            player.tick()
            guard ram[0x25] == 8, ram[0x27] == 9 else { throw Problem("卡带金手指写入检查失败。") }
            player.pause()
            guard player.paused else { throw Problem("暂停检查失败。") }
            let beforePause = player.video.frame
            player.tick()
            guard beforePause === player.video.frame else { throw Problem("暂停后游戏仍在运行。") }
            player.pause()
            player.clearCodes()
            // Rainfall starts each stage with a 50-frame lightning cooldown.
            for _ in 0..<60 { player.tick() }
            _ = player.key(40, down: true, repeatKey: false)
            _ = player.key(40, down: false, repeatKey: false)
            for _ in 0..<12 { player.tick() }
            guard ram[0x27] < 9 else { throw Problem("关闭金手指后，闪电没有恢复正常消耗。") }
            if CommandLine.arguments.count > 2 {
                let digest = player.game?.digest
                player.load(URL(fileURLWithPath: CommandLine.arguments[2]))
                guard player.errorText == nil, player.game?.digest == digest,
                      player.game?.url != player.demo, player.enabled.isEmpty else { throw Problem("压缩卡带读取检查失败。") }
                print("PASS: ZIP 卡带重新载入、内容识别和金手指重置。")
            }
            player.close()
            print("PASS: 内置卡带、画面、开始键、移动、金手指、暂停和退出。")
            exit(EXIT_SUCCESS)
        } catch {
            fputs("FAIL: \(error.localizedDescription)\n",stderr)
            exit(EXIT_FAILURE)
        }
    }
}

@main
struct StarArcadeApplication {
    static func main() {
        if CommandLine.arguments.contains("--check-shelf") { ArcadeAppDelegate.checkShelf(); return }
        if CommandLine.arguments.contains("--smoke-test") { ArcadeAppDelegate.smokeTest(); return }
        let app = NSApplication.shared
        let delegate = ArcadeAppDelegate()
        app.delegate = delegate
        app.run()
    }
}
