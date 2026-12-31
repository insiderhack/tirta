import Foundation

private var gagal = 0

/// Baris hasil langsung ditulis, supaya tetap terbaca kalau ujinya berhenti di tengah.
func mulai() { setvbuf(stdout, nil, _IONBF, 0) }

func cek(_ nama: String, _ ok: Bool, _ catatan: Any = "") {
    if !ok { gagal += 1 }
    print(ok ? "ok   " : "GAGAL", nama, catatan)
}

func selesai() -> Never {
    print(gagal == 0 ? "SEMUA OK" : "\(gagal) GAGAL")
    exit(gagal == 0 ? 0 : 1)
}

@MainActor func tunggu(_ detik: Double) async { try? await Task.sleep(for: .seconds(detik)) }
