import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

final class VideoOutput: ObservableObject {
    @Published var frame: CGImage?
    private let rgb = CGColorSpaceCreateDeviceRGB()
    func refresh() {
        let w = Int(fc_width()), h = Int(fc_height())
        guard w > 0, h > 0, let pixels = fc_pixels(),
              let provider = CGDataProvider(data: Data(bytes: pixels, count: w*h*4) as CFData) else { return }
        let format = CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue))
        frame = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w*4,
                        space: rgb, bitmapInfo: format, provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

private final class SoundOutput {
    let engine = AVAudioEngine(), node = AVAudioPlayerNode()
    var format: AVAudioFormat?
    var queued = 0, generation = 0
    init() { engine.attach(node) }
    func silence() {
        generation += 1
        node.stop()
        queued = 0
    }
    func start() throws {
        silence()
        if format?.sampleRate != fc_hz() {
            engine.stop()
            guard let pcm = AVAudioFormat(standardFormatWithSampleRate: fc_hz(), channels: 2) else { throw Problem("不支持此采样率。") }
            engine.connect(node, to: engine.mainMixerNode, format: pcm)
            format = pcm
        }
        if !engine.isRunning { try engine.start() }
    }
    func playFrame() {
        let count = fc_samples()
        guard count > 0, queued < 5, let pcm = format, let p = fc_sound(), engine.isRunning,
              let buffer = AVAudioPCMBuffer(pcmFormat: pcm, frameCapacity: AVAudioFrameCount(count)),
              let channels = buffer.floatChannelData else { return }
        buffer.frameLength = AVAudioFrameCount(count)
        for i in 0..<count {
            channels[0][i] = Float(p[i*2])/32768
            channels[1][i] = Float(p[i*2+1])/32768
        }
        queued += 1
        let current = generation
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                if let output = self, output.generation == current { output.queued -= 1 }
            }
        }
        if !node.isPlaying && queued >= 2 { node.play() }
    }
}

final class Player: ObservableObject {
    let profiles: [Profile], games: [GameEntry], demo: URL, storage: URL, resources: URL
    let video = VideoOutput()
    private lazy var sound = SoundOutput()
    private var timer: Timer?
    private var held: Set<UInt16> = []
    private var pulses: [UInt16] = [0,0]
    private var startFrames = 0
    private var frameCount = 0
    private var lastSave: Data?
    private var refreshHUD: UInt8 = 0
    @Published private(set) var game: Cartridge?
    @Published private(set) var manual: Profile?
    @Published private(set) var enabled = Set<String>()
    @Published private(set) var paused = false
    @Published private(set) var muted = false
    @Published private(set) var inactive = false
    @Published var errorText: String?
    @Published var library = false
    @Published var gameShelf = false
    @Published var gameQuery = ""
    @Published var selection = 0
    var current: Profile? { game?.profile ?? manual }
    var suggested: Profile? {
        guard let game, game.profile == nil,
              let title = games.first(where: { $0.digest == game.digest })?.suggestedProfile else { return nil }
        return profiles.first { $0.title == title }
    }
    var stopped: Bool { paused || inactive || library || gameShelf || errorText != nil }
    var bootableGames: Int { games.filter { $0.bootable }.count }
    var families: [String] { profiles.reduce(into: []) { if !$0.contains($1.family) { $0.append($1.family) } } }
    var total: Int { profiles.reduce(0) { $0 + $1.cheats.count } }

    init(resources: URL, storage: URL, muted: Bool = false) throws {
        self.resources = resources
        self.storage = storage
        self.muted = muted
        demo = resources.appendingPathComponent("Rainfall (Europe).nes")
        profiles = try JSONDecoder().decode([Profile].self, from: Data(contentsOf: resources.appendingPathComponent("cheats.json")))
        guard !profiles.isEmpty else { throw Problem("金手指库为空。") }
        games = try JSONDecoder().decode([GameEntry].self, from: Data(contentsOf: resources.appendingPathComponent("games.json")))
        guard games.count == 569, Set(games.map { $0.digest }).count == games.count else { throw Problem("内置游戏目录校验失败。") }
    }

    func load(_ url: URL) {
        do {
            let next = try Cartridge.read(url, profiles: profiles, demo: demo, storage: storage)
            try save()
            stopInput()
            timer?.invalidate()
            game = nil
            video.frame = nil
            enabled = []
            manual = nil
            library = false
            gameShelf = false
            paused = false
            frameCount = 0
            lastSave = nil
            refreshHUD = 0
            guard next.startCore(), fc_rate() > 0 else {
                fc_close()
                throw Problem("模拟器无法启动这张卡带。请检查游戏版本和文件完整性。")
            }
            game = next
            if let url = saveURL, FileManager.default.fileExists(atPath: url.path), let ptr = fc_save() {
                let stored = try Data(contentsOf: url)
                guard stored.count == fc_save_size() else { throw Problem("存档大小与卡带不匹配，已保留原存档。") }
                stored.copyBytes(to: ptr.assumingMemoryBound(to: UInt8.self), count: stored.count)
                lastSave = stored
            }
            if next.bundled { for _ in 0..<160 { fc_step(0,0) } }
            fc_step(0,0)
            video.refresh()
            if !muted { enableSound() }
            let clock = Timer(timeInterval: 1 / fc_rate(), repeats: true) { [weak self] _ in self?.tick() }
            timer = clock
            RunLoop.main.add(clock, forMode: .common)
        } catch {
            if timer?.isValid != true { game = nil; fc_close() }
            errorText = error.localizedDescription
        }
    }

    private var saveURL: URL? {
        guard let game, fc_save_size() > 0 else { return nil }
        return storage.appendingPathComponent(game.digest + ".sav")
    }
    func save() throws {
        guard let url = saveURL, let memory = fc_save() else { return }
        let bytes = Data(bytes: memory, count: fc_save_size())
        guard bytes != lastSave else { return }
        try FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
        try bytes.write(to: url, options: .atomic)
        lastSave = bytes
    }
    func close() {
        timer?.invalidate()
        stopInput()
        do { try save() } catch { errorText = error.localizedDescription }
        fc_close()
        game = nil
    }
    private func enableSound() {
        do { try sound.start() } catch { muted = true; errorText = "无法启动声音，可继续静音游戏。\n" + error.localizedDescription }
    }
    func toggleSound() {
        muted.toggle()
        if muted { sound.silence() } else if game != nil { enableSound() }
    }
    private func stopInput() {
        held.removeAll()
        pulses = [0,0]
        startFrames = 0
        if !muted && game != nil { sound.silence() }
    }
    func background(_ value: Bool) {
        inactive = value
        if value {
            stopInput()
            do { try save() } catch { errorText = error.localizedDescription }
        } else if !muted, game != nil { enableSound() }
    }
    func pause() {
        stopInput()
        paused.toggle()
        if !paused, !inactive, !muted, game != nil { enableSound() }
    }
    func showLibrary(_ value: Bool) {
        stopInput()
        gameShelf = false
        if value, let profile = current ?? suggested, let index = profiles.firstIndex(of: profile) { selection = index }
        library = value
        if !value, !inactive, !muted, game != nil { enableSound() }
    }
    func showGames(_ value: Bool) {
        stopInput()
        library = false
        gameQuery = ""
        gameShelf = value
        if !value, !inactive, !muted, game != nil { enableSound() }
    }
    func loadGame(_ entry: GameEntry) {
        let file = resources.appendingPathComponent(entry.file)
        guard let digest = try? Cartridge.sha1(Data(contentsOf: file)), digest == entry.digest else {
            errorText = "游戏卡带文件校验失败，请重新安装应用。"
            return
        }
        load(file)
    }
    func useManual(_ profile: Profile?) {
        guard let game, game.profile == nil else { return }
        enabled = []
        fc_clear()
        manual = profile
        showLibrary(false)
    }
    func setCode(_ code: String, _ on: Bool) {
        guard current?.cheats.contains(where: { $0.code == code }) == true else { return }
        if on { enabled.insert(code) } else { enabled.remove(code) }
        applyCodes()
    }
    func clearCodes() { enabled = []; applyCodes() }
    private func applyCodes() {
        fc_clear()
        for item in current?.cheats ?? [] where enabled.contains(item.code) { fc_enable(item.code) }
        if game?.bundled == true {
            refreshHUD = (enabled.contains("0025:08") ? 4 : 0) | (enabled.contains("0027:09") ? 16 : 0)
        }
    }
    func reset() {
        stopInput()
        paused = false
        fc_reset()
        if game?.bundled == true { for _ in 0..<160 { fc_step(0,0) } }
        applyCodes()
        video.refresh()
    }
    func start() {
        if paused { pause() } else { startFrames = 3 }
    }
    // Bit positions are libretro joypad IDs. Latch short taps through the next emulated frame.
    private static let keys: [UInt16:(Int,UInt16)] = [
        13:(0,16), 1:(0,32), 0:(0,64), 2:(0,128), 38:(0,1), 40:(0,256), 36:(0,8), 76:(0,8), 49:(0,4),
        126:(1,16),125:(1,32),123:(1,64),124:(1,128),43:(1,1),47:(1,256),44:(1,8),46:(1,4)
    ]
    func key(_ key: UInt16, down: Bool, repeatKey: Bool) -> Bool {
        if library || gameShelf {
            if key == 53 && down {
                if library { showLibrary(false) } else { showGames(false) }
                return true
            }
            return false
        }
        if key == 35 || key == 53 {
            if down && !repeatKey { pause() }
            return true
        }
        guard let (mapped,mask) = Self.keys[key] else { return false }
        let port = game?.bundled == true && (key == 123 || key == 124) ? 0 : mapped
        if !down { held.remove(key); return true }
        if repeatKey { return true }
        if paused && mask == 8 { pause(); return true }
        if !stopped { held.insert(key); pulses[port] |= mask }
        return true
    }
    func tick() {
        guard let game, !stopped else { return }
        var pads = pulses
        pulses = [0,0]
        for key in held {
            guard let (port,mask) = Self.keys[key] else { continue }
            pads[game.bundled && (key == 123 || key == 124) ? 0 : port] |= mask
        }
        if startFrames > 0 { pads[0] |= 8; startFrames -= 1 }
        // Rainfall uses dirty bits for the life and lightning counters in its HUD.
        if game.bundled, refreshHUD > 0, let ram = fc_ram(), ram[0x29] == 0 {
            ram[0x24] |= refreshHUD
            refreshHUD = 0
        }
        fc_step(pads[0], pads[1])
        video.refresh()
        if !muted { sound.playFrame() }
        frameCount += 1
        if frameCount % 600 == 0 {
            do { try save() } catch { errorText = error.localizedDescription }
        }
    }
}
