import AppKit
import Observation

/// Menanyakan versi terbaru ke GitHub sekali sehari. Yang diminta hanya daftar rilis; tidak ada data Mac yang ikut dikirim.
/// Tirta tidak mengunduh atau memasang apa pun sendiri.
@MainActor @Observable
final class Updates {
    struct Release: Equatable, Sendable {
        var version: String
        var url: URL
    }
    enum State { case idle, checking, failed }

    static let shared = Updates()
    private static let day = 86_400.0

    /// Setiap rilis punya dua file, dan ini yang cocok untuk Mac ini. Ditanyakan ke macOS, bukan dilihat dari
    /// versi yang sedang berjalan, karena versi Intel juga bisa berjalan di Apple Silicon lewat Rosetta.
    static let chip: String = {
        var isAppleSilicon: Int32 = 0
        var size = MemoryLayout<Int32>.size
        // Di Mac Intel kuncinya tidak ada, jadi nilainya tetap 0.
        sysctlbyname("hw.optional.arm64", &isAppleSilicon, &size, nil, 0)
        return isAppleSilicon == 1 ? "Apple Silicon" : "Intel"
    }()

    /// Terisi kalau ada versi yang lebih baru dari yang sedang berjalan.
    private(set) var newer: Release?
    private(set) var state = State.idle
    @ObservationIgnored private var loop: Task<Void, Never>?

    private var current: String? { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String }

    func start() {
        guard let current, loop == nil else { return }
        if Preferences.shared.checksUpdates, let tag = UserDefaults.standard.string(forKey: "updateFound") {
            newer = Self.release(tag).flatMap { Self.isNewer($0.version, than: current) ? $0 : nil }
        }
        loop = Task {
            // Saat login jaringan sering belum siap.
            try? await Task.sleep(for: .seconds(15), tolerance: .seconds(5))
            while !Task.isCancelled {
                let age = Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: "updateChecked")
                if Preferences.shared.checksUpdates, age > Self.day || age < 0 { await check() }
                // Yang gagal dicoba lagi sejam kemudian.
                try? await Task.sleep(for: .seconds(3600), tolerance: .seconds(600))
            }
        }
    }

    func stop() {
        (newer, state) = (nil, .idle)
        UserDefaults.standard.removeObject(forKey: "updateFound")
        UserDefaults.standard.removeObject(forKey: "updateChecked")
    }

    func check() async {
        guard let current, state != .checking else { return }
        state = .checking
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/insiderhack/tirta/releases?per_page=10")!, timeoutInterval: 15)
        request.setValue("Tirta", forHTTPHeaderField: "User-Agent")
        // Tanpa ini macOS menyertakan daftar bahasa pengguna.
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
              let releases = Self.releases(data) else {
            state = .failed
            return
        }
        state = .idle
        // Bisa saja dimatikan selama menunggu jawaban.
        guard Preferences.shared.checksUpdates else { return }
        newer = Self.newest(releases, than: current)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "updateChecked")
        UserDefaults.standard.set(newer.map { "v" + $0.version }, forKey: "updateFound")
    }

    struct Entry: Decodable { var tag_name: String; var draft: Bool; var prerelease: Bool }

    nonisolated static func releases(_ data: Data) -> [Entry]? { try? JSONDecoder().decode([Entry].self, from: data) }

    /// Selama masih 0.x, semua rilis adalah beta. Setelah 1.0, beta tidak ditawarkan ke pemakai versi biasa.
    nonisolated static func newest(_ releases: [Entry], than current: String) -> Release? {
        let takesBeta = current.hasPrefix("0.")
        return releases.filter { !$0.draft && (takesBeta || !$0.prerelease) }.compactMap { release($0.tag_name) }
            .filter { isNewer($0.version, than: current) }
            .max { isNewer($1.version, than: $0.version) }
    }

    /// Alamatnya disusun di sini dari nomor versi yang sudah diperiksa, bukan diambil dari jawaban server.
    nonisolated static func release(_ tag: String) -> Release? {
        guard let match = tag.wholeMatch(of: #/v(\d{1,4}(?:\.\d{1,4}){1,3})(-beta)?/#) else { return nil }
        let version = String(match.1)
        let name = version.hasPrefix("0.") ? "v\(version)-beta" : tag
        return URL(string: "https://github.com/insiderhack/tirta/releases/tag/\(name)").map { Release(version: version, url: $0) }
    }

    nonisolated static func isNewer(_ version: String, than other: String) -> Bool {
        let a = version.split(separator: ".").map { Int($0) ?? 0 }, b = other.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let (x, y) = (index < a.count ? a[index] : 0, index < b.count ? b[index] : 0)
            if x != y { return x > y }
        }
        return false
    }
}
