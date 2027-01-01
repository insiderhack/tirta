/// Nilai yang mahal dibaca dan jarang berubah. Yang lama dipakai terus sampai jedanya habis.
struct Paced<Value> {
    private var kept: (value: Value, at: ContinuousClock.Instant)?

    /// Yang tidak lolos `isGood` tidak disimpan, supaya pembacaan yang gagal dicoba lagi di kesempatan berikutnya.
    mutating func value(every gap: Duration, at now: ContinuousClock.Instant = .now, isGood: (Value) -> Bool = { _ in true }, read: () -> Value) -> Value {
        if let kept, now - kept.at < gap { return kept.value }
        let value = read()
        kept = isGood(value) ? (value, now) : nil
        return value
    }
}
