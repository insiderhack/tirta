import Darwin
import Foundation

/// Proses milik user yang login, digabung per aplikasi. Misalnya 36 proses Safari menjadi satu "Safari".
/// Proses root butuh hak admin, jadi di UI masuk ke bagian "Sistem".
struct ProcessSampler {
    private struct Owner { var id: String; var name: String; var path: String?; var start: UInt64 = 0 }

    private struct Counters { var time, read, written: UInt64 }

    private var previous: [Int32: Counters] = [:]
    private var previousTime: UInt64 = 0
    private var owners: [Int32: Owner] = [:]
    /// Lama satu satuan mach_absolute_time, dalam detik.
    private let tick: Double = {
        var base = mach_timebase_info()
        mach_timebase_info(&base)
        return Double(base.numer) / Double(base.denom) / 1e9
    }()
    private let threadCount = Double(ProcessInfo.processInfo.activeProcessorCount)

    /// API macOS yang tidak didokumentasikan: menjawab "proses ini bekerja untuk aplikasi mana?".
    /// Bila suatu saat hilang, tiap proses dianggap berdiri sendiri.
    private static let responsiblePID: (@convention(c) (pid_t) -> pid_t)? = {
        let defaultHandle = UnsafeMutableRawPointer(bitPattern: -2)
        guard let symbol = dlsym(defaultHandle, "responsibility_get_pid_responsible_for_pid") else { return nil }
        return unsafeBitCast(symbol, to: (@convention(c) (pid_t) -> pid_t).self)
    }()

    mutating func sample() -> AppList {
        var pids = [Int32](repeating: 0, count: Int(proc_listallpids(nil, 0)) + 64)
        let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.stride))
        guard count > 0 else { return AppList() }

        // Waktu CPU proses dan mach_absolute_time memakai satuan yang sama.
        let now = mach_absolute_time()
        let elapsed = Double(max(now - previousTime, 1))
        var times: [Int32: Counters] = [:]
        var liveOwners: [Int32: Owner] = [:]
        var apps: [String: AppUsage] = [:]
        var list = AppList()

        for pid in pids.prefix(Int(count)) where pid > 0 {
            var info = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard status == 0 else { continue }
            let time = info.ri_user_time + info.ri_system_time
            let counters = Counters(time: time, read: info.ri_diskio_bytesread, written: info.ri_diskio_byteswritten)
            times[pid] = counters
            var cpu = 0.0, disk = Throughput()
            // Nomor proses bisa dipakai ulang, terutama setelah lama tidak dibaca. Waktu mulainya memastikan prosesnya sama.
            let start = info.ri_proc_start_abstime, isSame = owners[pid]?.start == start
            if isSame, let old = previous[pid], time >= old.time {
                cpu = Double(time - old.time) / elapsed / threadCount
                // Tanpa tambahan beban: angkanya datang bersama waktu CPU.
                if counters.read >= old.read { disk.incoming = Double(counters.read - old.read) / (elapsed * tick) }
                if counters.written >= old.written { disk.outgoing = Double(counters.written - old.written) / (elapsed * tick) }
            } else if previousTime > 0, start >= previousTime {
                // Proses baru lahir di antara dua pembacaan: semua waktunya milik selang ini.
                cpu = Double(time) / elapsed / threadCount
                disk = Throughput(incoming: Double(counters.read) / (elapsed * tick), outgoing: Double(counters.written) / (elapsed * tick))
            }

            var owner = (isSame ? owners[pid] : nil) ?? Self.findOwner(of: pid)
            owner.start = start
            liveOwners[pid] = owner
            if pid == getpid() { list.own = (cpu, info.ri_phys_footprint) }
            apps[owner.id, default: AppUsage(id: owner.id, name: owner.name, path: owner.path)].cpu += cpu
            apps[owner.id]?.memory += info.ri_phys_footprint
            apps[owner.id]?.processes += 1
            apps[owner.id]?.disk.incoming += disk.incoming
            apps[owner.id]?.disk.outgoing += disk.outgoing
        }
        previous = times
        previousTime = now
        owners = liveOwners
        list.apps = Array(apps.values)
        // Sama dengan yang tertulis di daftar, termasuk proses pembantunya, supaya Tirta tidak menyebut dua angka untuk dirinya sendiri.
        // Kalau dijalankan aplikasi lain, misalnya Xcode, barisnya di daftar milik aplikasi itu, jadi dipakai angka prosesnya saja.
        if let own = liveOwners[getpid()], own.path == Bundle.main.bundlePath, let app = apps[own.id] { list.own = (app.cpu, app.memory) }
        return list
    }

    /// Aplikasi pemilik satu proses, atau nil kalau bukan bagian dari aplikasi.
    static func app(of pid: Int32) -> (path: String, name: String)? {
        let owner = findOwner(of: pid)
        return owner.path.map { ($0, owner.name) }
    }

    private static func findOwner(of pid: Int32) -> Owner {
        let responsible = responsiblePID?(pid) ?? pid
        let owner = responsible > 0 ? responsible : pid
        var buffer = [CChar](repeating: 0, count: 4096)
        if proc_pidpath(owner, &buffer, UInt32(buffer.count)) > 0 {
            let path = String(cString: buffer)
            // Bundle terluar: Docker.app/.../Docker Desktop.app tetap dihitung sebagai Docker.
            if let range = path.range(of: ".app/") {
                let bundle = String(path[..<range.lowerBound]) + ".app"
                let name = FileManager.default.displayName(atPath: bundle).replacingOccurrences(of: ".app", with: "")
                return Owner(id: bundle, name: name, path: bundle)
            }
        }
        var name = [CChar](repeating: 0, count: 256)
        proc_name(owner, &name, UInt32(name.count))
        return Owner(id: String(cString: name), name: String(cString: name), path: nil)
    }
}
