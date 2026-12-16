import Foundation
import CryptoKit

struct GameEntry: Codable, Hashable, Identifiable {
    let title, file, digest, cover, preview: String
    let suggestedProfile: String?
    let bootable, requested, exactCheatMatch: Bool
    var id: String { digest }
}

struct Cheat: Codable, Hashable {
    let title, code: String
}
struct Profile: Codable, Hashable {
    let family, title, rom: String
    let hashes: [String]
    let cheats: [Cheat]
}
struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct Cartridge {
    let url: URL
    let title: String
    let digest: String
    let profile: Profile?
    let bundled: Bool
    let launchImage: Data?
    // Only these exact dumps need corrected bank wiring. Keep the original
    // file and its digest for cartridge identity, saves and cheat matching.
    private static func mappedImage(_ data: Data, digest: String) -> Data? {
        var bytes = data
        let bank = 16384
        switch digest {
        case "3D21EE0B0A632A8C7CCBEA6CE5BDE8D880C37223": // 龙珠英雄
            // The first translation splash re-enables NMI before restoring
            // the bank. Keep PPUCTRL at $08 until the second splash restores it.
            let splash = 16 + 0x37019
            bytes[splash] = 0xA9
            bytes[splash + 1] = 0x08
        case "F5F295588EF93BB1AC44D16DF184AC67AB678167", // 热血篮球
             "B1085A5F0C6F45A9E40EBF782455D80D410D173F": // 热血硬派
            let end = 16 + 9 * bank
            bytes = data.prefix(end)
            bytes[4] = 16
            for _ in 0..<7 { bytes.append(data[(end-bank)..<end]) }
            bytes.append(data.dropFirst(end))
        case "94B52FDEDE6D334BAEBA06026492EF50CC37407C": // 希特勒复活
            bytes = data.prefix(16 + 15 * bank)
            bytes[4] = 32
            bytes.append(data.suffix(bank))
            for _ in 0..<8 { bytes.append(data.suffix(2 * bank)) }
        case "A060B8A59FDDB1B65F6B4E7654954D0DC8AB4195": // 吞食天地Ⅱ · Mapper 198
            bytes[6] = 0x63
            bytes[7] = 0xC0
        case "61C396D07AAE17B391121F07CF9BA92BEC0CA736", // 汤姆历险记
             "C2ADD8E26655BA9B6774197DC1A6E730F0A92C0B": // 风云 · Mapper 199
            bytes[6] = 0x72
            bytes[7] = 0xC0
        default: return nil
        }
        return bytes
    }
    func startCore() -> Bool {
        guard let launchImage else { return fc_load(url.path) }
        return launchImage.withUnsafeBytes { fc_load_bytes(url.path, $0.baseAddress, $0.count) }
    }
    static let limit = 16 * 1024 * 1024
    static func sha1(_ data: Data) -> String {
        Insecure.SHA1.hash(data: data).map { String(format: "%02X", $0) }.joined()
    }
    static func read(_ url: URL, profiles: [Profile], demo: URL, storage: URL) throws -> Cartridge {
        let zipped = url.pathExtension.lowercased() == "zip"
        let name: String
        let data: Data
        if zipped {
            let listing = try unzip(["-Z1", url.path], limit: 1048576)
            let entries = String(decoding: listing, as: UTF8.self).split(separator: "\n").map(String.init).filter {
                $0.lowercased().hasSuffix(".nes") && !$0.hasPrefix("__MACOSX/") && !($0 as NSString).lastPathComponent.hasPrefix("._")
            }
            guard entries.count == 1, let entry = entries.first, !entry.hasPrefix("-") else {
                throw Problem("请选择只含一张 .nes 卡带的 ZIP，或先解压再选择游戏。")
            }
            name = (entry as NSString).lastPathComponent
            var escaped = ""
            for c in entry {
                if "[]?*\\".contains(c) { escaped.append("\\") }
                escaped.append(c)
            }
            data = try unzip(["-p", url.path, escaped], limit: limit)
        } else {
            guard url.pathExtension.lowercased() == "nes", let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= limit else {
                throw Problem("请选择 .nes 卡带或只含一张卡带的 .zip 文件。")
            }
            name = url.lastPathComponent
            data = try Data(contentsOf: url, options: .mappedIfSafe)
        }
        guard data.count >= 16, data.prefix(4) == Data([78,69,83,26]) else { throw Problem("没有识别到 FC 卡带文件头，请换一个完整的 .nes 文件。") }
        let offset = (data[6] & 4) != 0 ? 528 : 16
        let nes2 = data[7] & 12 == 8
        func bankSize(_ low: UInt8, _ high: UInt8, _ unit: Int) -> Int {
            if nes2 && high == 15 {
                let exponent = Int(low >> 2)
                return exponent > 24 ? limit+1 : (1 << exponent) * (1 + Int(low & 3)*2)
            }
            return (Int(low) + (nes2 ? 256*Int(high) : 0)) * unit
        }
        let prg = bankSize(data[4], data[9] & 15, 16384)
        let chr = bankSize(data[5], data[9] >> 4, 8192)
        guard prg > 0, data.count >= offset+prg+chr, data.count <= limit else { throw Problem("这张卡带的数据不完整或容量不支持。") }
        let digest = sha1(data), bare = sha1(data.subdata(in: offset..<(offset+prg+chr)))
        let isDemo = digest == sha1(try Data(contentsOf: demo))
        let match = profiles.first { $0.hashes.contains(digest) || $0.hashes.contains(bare) }
        var gameURL = url
        if zipped {
            let folder = storage.appendingPathComponent("ZIP").appendingPathComponent(digest)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            gameURL = folder.appendingPathComponent(name)
            try data.write(to: gameURL, options: .atomic)
        }
        let rain = Profile(family: "Rainfall", title: "Rainfall · 雨滴", rom: "Rainfall (Europe)", hashes: [digest], cheats: [
            Cheat(title: "无限生命", code: "0025:08"), Cheat(title: "无限闪电", code: "0027:09")])
        return Cartridge(url: gameURL, title: isDemo ? rain.title : match?.title ?? (name as NSString).deletingPathExtension,
                         digest: digest, profile: isDemo ? rain : match, bundled: isDemo,
                         launchImage: mappedImage(data, digest: digest))
    }
    // Stream the one selected member. Never extract archive paths to the filesystem.
    private static func unzip(_ arguments: [String], limit: Int) throws -> Data {
        let task = Process(), pipe = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        task.arguments = arguments
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        try task.run()
        var out = Data()
        while let chunk = try pipe.fileHandleForReading.read(upToCount: 65536), !chunk.isEmpty {
            guard out.count + chunk.count <= limit else {
                task.terminate(); throw Problem("压缩包过大，请直接选择单个 .nes 文件。")
            }
            out.append(chunk)
        }
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw Problem("无法读取 ZIP，请解压后直接打开 .nes 文件。") }
        return out
    }
}
