import SwiftUI
import UniformTypeIdentifiers

private let gold = Color(red: 1, green: 0.75, blue: 0.34)
private let mint = Color(red: 0.39, green: 0.9, blue: 0.74)
private let ink = Color(red: 0.065, green: 0.073, blue: 0.107)
private let panel = Color(red: 0.108, green: 0.119, blue: 0.166)
private let subtle = Color(red: 0.68, green: 0.71, blue: 0.79)
private let edge = Color.white.opacity(0.09)

struct PadButton: ButtonStyle {
    var highlight = false
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 14).frame(height: 36)
            .foregroundColor(highlight ? ink : .white)
            .background(highlight ? gold : Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.65 : 1)
            .contentShape(Rectangle())
    }
}
private struct FrameView: View {
    @ObservedObject var video: VideoOutput
    var body: some View {
        if let image = video.frame {
            Image(decorative: image, scale: 1).resizable().interpolation(.none)
                .aspectRatio(4.0/3, contentMode: .fit)
        } else {
            Label("请打开一张 FC 卡带", systemImage: "gamecontroller").foregroundColor(subtle)
        }
    }
}

struct Console: View {
    @ObservedObject var player: Player
    var open: () -> Void
    @State private var dropping = false
    private var isDemo: Bool { player.game?.bundled == true }
    private var error: Binding<Bool> { Binding(get: { player.errorText != nil }, set: { if !$0 { player.errorText = nil } }) }
    var body: some View {
        ZStack {
            ink.ignoresSafeArea()
            VStack(spacing: 18) {
                header
                HStack(alignment: .top, spacing: 18) {
                    VStack(spacing: 14) { screen; transport }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 14) { cheatPanel; controls }.frame(width: 304)
                }
            }.padding(.horizontal, 24).padding(.vertical, 20)
            .disabled(player.library || player.gameShelf)
            if player.library || player.gameShelf {
                Color.black.opacity(0.65).ignoresSafeArea().onTapGesture {
                    if player.gameShelf { player.showGames(false) } else { player.showLibrary(false) }
                }
                if player.gameShelf {
                    GameShelf(player: player, open: open).frame(maxWidth: 1040, maxHeight: 700).padding(16)
                } else {
                    Library(player: player, open: open).frame(width: 740, height: 552)
                }
            }
            if dropping {
                RoundedRectangle(cornerRadius: 18).fill(ink.opacity(0.94)).padding(8)
                Label("松开以载入卡带", systemImage: "arrow.down.doc.fill").font(.title2.bold()).foregroundColor(gold)
            }
        }
        .foregroundColor(.white).tint(gold).preferredColorScheme(.dark)
        .buttonStyle(PadButton())
        .onDrop(of: [.fileURL], isTargeted: $dropping) { providers in
            guard let item = providers.first else { return false }
            item.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                guard let data, let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                DispatchQueue.main.async { player.load(url) }
            }
            return true
        }
        .alert("星火游戏厅", isPresented: error) { Button("好") { player.errorText = nil } } message: { Text(player.errorText ?? "") }
    }
    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "gamecontroller.fill").font(.system(size: 29)).foregroundColor(gold)
            Text("星火游戏厅").font(.system(size: 21, weight: .heavy))
            Text("FC / NES").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundColor(subtle)
            Spacer()
            if !isDemo { Button("内置试玩") { player.load(player.demo) } }
            Button { player.showGames(true) } label: { Label("游戏库 · \(player.games.count)", systemImage: "square.grid.2x2") }.buttonStyle(PadButton(highlight: true))
            Button { player.showLibrary(true) } label: { Label("金手指库 · \(player.families.count) 款", systemImage: "books.vertical") }
            Button(action: open) { Label("打开卡带", systemImage: "folder") }.help("打开 .nes 或 .zip，也可以拖到窗口中  ⌘O")
        }
    }
    private var screen: some View {
        ZStack {
            Color.black
            FrameView(video: player.video)
            if player.paused || player.inactive && !player.library {
                Color.black.opacity(0.56)
                Button { if player.paused { player.pause() } } label: {
                    Label(player.paused ? "继续游戏  P" : "已暂停", systemImage: "play.fill")
                }.buttonStyle(PadButton(highlight: true))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(edge, lineWidth: 1))
    }
    private var transport: some View {
        HStack(spacing: 9) {
            VStack(alignment: .leading, spacing: 4) {
                Text(player.game?.title ?? "未载入卡带").font(.system(size: 17,weight: .bold)).lineLimit(1)
                HStack(spacing: 6) {
                    Circle().fill(player.stopped ? gold : mint).frame(width: 6, height: 6)
                    Text(isDemo ? "内置试玩  ·  单人" : player.game != nil ? "本地卡带" : "支持 .nes 和 .zip").foregroundColor(subtle).font(.caption)
                }
            }
            Spacer(minLength: 2)
            Button { player.toggleSound() } label: { Image(systemName: player.muted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 16) }.help(player.muted ? "打开声音" : "静音")
            Button { player.reset() } label: { Image(systemName: "arrow.counterclockwise") }.help("重新启动卡带").disabled(player.game == nil)
            Button { player.pause() } label: { Image(systemName: player.paused ? "play.fill" : "pause.fill").frame(width: 12) }.help("暂停或继续  P").disabled(player.game == nil)
            Button { player.start() } label: { Label(player.paused ? "继续" : "开始  ↩", systemImage: "play.fill") }
                .buttonStyle(PadButton(highlight: true)).disabled(player.game == nil).help("模拟手柄 START 键")
        }
    }
    private var cheatPanel: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Image(systemName: "bolt.fill").foregroundColor(gold)
                Text("金手指").font(.system(size: 18, weight: .bold))
                Spacer()
                Text("已开 \(player.enabled.count) 项").foregroundColor(player.enabled.isEmpty ? subtle : mint).font(.caption)
            }
            Divider()
            if let profile = player.current {
                HStack {
                    Text(profile.title).lineLimit(1).font(.system(size: 14, weight: .semibold))
                    Spacer()
                    if player.manual != nil {
                        Button("取消匹配") { player.useManual(nil) }.buttonStyle(.plain).foregroundColor(gold)
                    } else {
                        Text(isDemo ? "内置" : "已匹配").font(.caption).foregroundColor(mint)
                    }
                }
                ScrollView {
                    VStack(spacing: 7) {
                        ForEach(profile.cheats, id: \.code) { item in
                            Toggle(isOn: Binding(get: { player.enabled.contains(item.code) }, set: { player.setCode(item.code, $0) })) {
                                Text(item.title).font(.system(size: 14, weight: .medium)).frame(maxWidth: .infinity, alignment: .leading)
                            }.toggleStyle(.switch).tint(mint).padding(11).background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
                            .help(item.code)
                        }
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                if isDemo {
                    Text("移动云朵接住雨滴。漏接会掉一颗心，按 K 消耗闪电清屏。")
                        .foregroundColor(subtle).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("开局类代码开启后，需重新启动卡带。")
                        .foregroundColor(subtle).font(.caption).fixedSize(horizontal: false, vertical: true)
                }
                if !player.enabled.isEmpty {
                    Button("全部关闭") { player.clearCodes() }.buttonStyle(.plain).foregroundColor(gold)
                }
            } else {
                if let suggestion = player.suggested {
                    Text("汉化版可试用原版代码，部分效果可能不同。选好版本后再打开需要的开关。")
                        .foregroundColor(subtle).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                    Button("试用 " + suggestion.title) { player.useManual(suggestion) }.buttonStyle(PadButton(highlight: true))
                } else {
                    Text(player.game == nil ? "打开卡带后自动匹配对应的金手指。" : "未匹配到此版本。汉化版可尝试手动选择原版，部分代码可能不适用。")
                        .foregroundColor(subtle).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
                }
                Button("查看版本") { player.showLibrary(true) }
                Spacer()
            }
        }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(panel, in: RoundedRectangle(cornerRadius: 14))
    }
    private func hint(_ name: String, _ keys: String) -> some View {
        HStack {
            Text(name).foregroundColor(subtle)
            Spacer()
            Text(keys).font(.system(size: 12,weight: .bold,design: .monospaced)).padding(.horizontal, 7).padding(.vertical, 4)
                .background(Color.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 5))
        }
    }
    private var controls: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("键盘操作",systemImage: "keyboard").font(.system(size: 15,weight: .bold)).padding(.bottom, 3)
            if isDemo {
                hint("移动", "A D  /  ← →")
                hint("闪电", "K")
                hint("开始 / 暂停", "回车")
            } else {
                hint("1P 方向 · B / A", "WASD  ·  J K")
                hint("1P 选择 · 开始", "空格  ·  回车")
                Divider()
                hint("2P 方向 · B / A", "↑↓←→  ·  , .")
                hint("2P 选择 · 开始", "M  ·  /")
            }
            hint("暂停模拟器", "P")
        }.padding(18).background(panel, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct Library: View {
    @ObservedObject var player: Player
    var open: () -> Void
    private var profile: Profile { player.profiles[player.selection] }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("金手指库",systemImage: "books.vertical").font(.title2.bold())
                Text("\(player.families.count) 款  ·  \(player.profiles.count) 个版本  ·  \(player.total) 项").foregroundColor(subtle)
                Spacer()
                Button { player.showLibrary(false) } label: { Image(systemName: "xmark.circle.fill").font(.title2) }.buttonStyle(.plain).help("关闭  Esc")
            }
            Text("这里收录的是金手指代码。打开对应的游戏文件后即可使用。 ").foregroundColor(subtle)
            Divider()
            HStack(spacing: 20) {
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(player.families, id: \.self) { name in
                            Button {
                                if let index = player.profiles.firstIndex(where: { $0.family == name }) { player.selection = index }
                            } label: {
                                HStack {
                                    Text(name).fontWeight(.medium)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption2)
                                }.foregroundColor(name == profile.family ? ink : .white)
                                .padding(.horizontal, 12).frame(height: 32)
                                .background(name == profile.family ? gold : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }.padding(.trailing, 8)
                }.frame(width: 162)
                Divider()
                VStack(alignment: .leading,spacing: 10) {
                    Picker("游戏版本", selection: $player.selection) {
                        ForEach(player.profiles.indices.filter { player.profiles[$0].family == profile.family }, id: \.self) { i in
                            Text(player.profiles[i].title).tag(i)
                        }
                    }.pickerStyle(.menu)
                    Text(profile.rom).foregroundColor(subtle).font(.callout).lineLimit(1).minimumScaleFactor(0.75)
                    ScrollView {
                        VStack(spacing: 1) {
                            ForEach(profile.cheats, id: \.code) { cheat in
                                HStack {
                                    Text(cheat.title).layoutPriority(1)
                                    Spacer()
                                    Text(cheat.code).font(.system(size: 11,design: .monospaced)).foregroundColor(mint).textSelection(.enabled)
                                }.padding(.horizontal, 12).frame(minHeight: 36).background(ink.opacity(0.65))
                            }
                        }.clipShape(RoundedRectangle(cornerRadius: 8))
                    }.id(profile.title)
                    HStack {
                        if player.game?.profile == profile {
                            Button("回到当前游戏") { player.showLibrary(false) }
                        } else if player.game != nil && player.game?.profile == nil {
                            Button("为当前卡带使用此版本") { player.useManual(profile) }
                        } else {
                            Text("需要对应的 .nes 或 .zip 卡带").font(.caption).foregroundColor(subtle)
                        }
                        Spacer()
                        Button("打开卡带", action: open).buttonStyle(PadButton(highlight: true))
                    }
                }
            }
        }.padding(24).background(panel, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(edge))
    }
}
