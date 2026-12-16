import SwiftUI
import AppKit

struct GameShelf: View {
    @ObservedObject var player: Player
    var open: () -> Void
    @State private var requestedOnly = false
    private let columns = [GridItem(.adaptive(minimum: 174, maximum: 210), spacing: 12)]
    private var games: [GameEntry] {
        let query = player.gameQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let search = ["松鼠大战":"松鼠大作战", "热血篮球":"街头篮球"][query] ?? query
        return player.games.filter { game in
            let requestedMatches = !requestedOnly || game.requested
            let queryMatches = search.isEmpty || game.title.localizedCaseInsensitiveContains(search)
                || game.file.localizedCaseInsensitiveContains(search)
            return requestedMatches && queryMatches
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "square.grid.2x2.fill").foregroundColor(Color(red:1,green:0.75,blue:0.34))
                Text("FC 游戏库").font(.title2.bold())
                Text("\(player.games.count) 款").foregroundColor(.secondary)
                Spacer()
                Button { player.showGames(false) } label: { Image(systemName:"xmark.circle.fill").font(.title2) }
                    .buttonStyle(.plain).help("返回游戏厅  Esc")
            }
            HStack(spacing: 12) {
                TextField("搜索游戏名称", text: $player.gameQuery).textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260).accessibilityLabel("搜索游戏名称")
                Button {
                    requestedOnly.toggle()
                } label: {
                    Label("我点名的 \(player.games.filter { $0.requested }.count) 款", systemImage: requestedOnly ? "checkmark.circle.fill" : "star")
                }.buttonStyle(PadButton(highlight: requestedOnly))
                Spacer()
                Text("悬停预览游戏画面，点击启动").font(.caption).foregroundColor(.secondary)
            }
            Divider()
            if games.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.largeTitle).foregroundColor(.secondary)
                    Text("没有找到游戏").font(.headline)
                    Text("试试简称或汉化名。").foregroundColor(.secondary)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, alignment:.leading, spacing:12) {
                        ForEach(games) { game in
                            GameTile(game:game, resources:player.resources) { player.loadGame(game) }
                        }
                    }.padding(.vertical,3).padding(.horizontal,2)
                }.id(player.gameQuery + String(requestedOnly))
            }
            HStack {
                Label("\(player.bootableGames) 款通过模拟器启动画面测试",systemImage:"checkmark.circle.fill")
                    .foregroundColor(Color(red:0.39,green:0.9,blue:0.74))
                Spacer()
                Button("打开本地卡带…",action:open)
                Button("返回游戏厅") { player.showGames(false) }.buttonStyle(PadButton(highlight:true))
            }.font(.caption)
        }
        .padding(22)
        .background(Color(red:0.108,green:0.119,blue:0.166),in:RoundedRectangle(cornerRadius:18))
        .overlay(RoundedRectangle(cornerRadius:18).stroke(Color.white.opacity(0.1)))
    }
}

private struct GameTile: View {
    let game: GameEntry
    let resources: URL
    var play: () -> Void
    @State private var showingGameplay = false
    private func image(_ path: String) -> NSImage? {
        guard !path.isEmpty else { return nil }
        return NSImage(contentsOf: resources.appendingPathComponent(path))
    }
    private var displayedImage: NSImage? {
        let primary = image(showingGameplay ? game.preview : game.cover)
        return primary ?? image(showingGameplay ? game.cover : game.preview)
    }
    var body: some View {
        Button(action:play) {
            VStack(alignment:.leading,spacing:7) {
                ZStack(alignment:.topLeading) {
                    if let displayedImage {
                        Image(nsImage:displayedImage).resizable().interpolation(.none).aspectRatio(4.0/3,contentMode:.fit)
                    } else {
                        RoundedRectangle(cornerRadius:8).fill(Color.black.opacity(0.35)).aspectRatio(4.0/3,contentMode:.fit)
                            .overlay(Image(systemName:"gamecontroller.fill").font(.system(size:32)).foregroundColor(.white.opacity(0.3)))
                    }
                    if game.requested {
                        Image(systemName:"star.fill").font(.system(size:11,weight:.bold)).foregroundColor(Color(red:1,green:0.75,blue:0.34))
                            .padding(7).background(Color.black.opacity(0.68),in:RoundedRectangle(cornerRadius:0))
                    }
                    Text(game.cover == game.preview ? "运行截图" : showingGameplay ? "游戏画面" : "标题画面")
                        .font(.system(size:9,weight:.semibold)).foregroundColor(.white)
                        .padding(.horizontal,6).padding(.vertical,4)
                        .background(Color.black.opacity(0.7),in:RoundedRectangle(cornerRadius:5))
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.bottomTrailing).padding(6)
                }.clipShape(RoundedRectangle(cornerRadius:8))
                Text(game.title).font(.system(size:13,weight:.semibold)).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)
                HStack(spacing:5) {
                    Circle().fill(game.bootable ? Color(red:0.39,green:0.9,blue:0.74) : Color.orange).frame(width:6,height:6)
                    Text(game.bootable ? "启动测试通过" : "启动待检查").font(.system(size:10)).foregroundColor(.secondary)
                    Spacer(minLength:0)
                    if game.exactCheatMatch || game.suggestedProfile != nil {
                        Text(game.exactCheatMatch ? "金手指" : "金手指可试用").font(.system(size:10,weight:.semibold)).foregroundColor(Color(red:1,green:0.75,blue:0.34))
                    }
                }
            }
            .padding(8)
            .background(Color.white.opacity(0.045),in:RoundedRectangle(cornerRadius:11))
            .contentShape(RoundedRectangle(cornerRadius:11))
        }
        .buttonStyle(.plain)
        .onHover { showingGameplay = $0 }
        .help(game.file + (game.bootable ? "" : " · 此卡带尚未通过本机模拟器启动检查"))
    }
}
