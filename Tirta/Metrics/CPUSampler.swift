import Darwin

/// Menghitung pemakaian CPU dari selisih "tick" antara dua pembacaan.
struct CPUSampler {
    private let host = mach_host_self()
    private var previous: [UInt32] = []
    private let kinds = CoreKinds.read()

    mutating func sample() -> CPUUsage {
        var threadCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &threadCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return CPUUsage() }
        // Kernel mengalokasikan memori ini untuk kita, jadi wajib dibebaskan.
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        }

        let current = (0..<Int(infoCount)).map { UInt32(bitPattern: info[$0]) }
        defer { previous = current }
        guard previous.count == current.count else {
            return CPUUsage(total: 0, threads: Array(repeating: 0, count: Int(threadCount)))
        }

        let states = Int(CPU_STATE_MAX)
        var busySum = 0.0, tickSum = 0.0
        var threads: [Double] = []
        threads.reserveCapacity(Int(threadCount))
        for thread in 0..<Int(threadCount) {
            var ticks = 0.0, idle = 0.0
            for state in 0..<states {
                let index = thread * states + state
                let delta = Double(current[index] &- previous[index])
                ticks += delta
                if state == Int(CPU_STATE_IDLE) { idle = delta }
            }
            threads.append(ticks > 0 ? (ticks - idle) / ticks : 0)
            busySum += ticks - idle
            tickSum += ticks
        }
        var usage = CPUUsage(total: tickSum > 0 ? busySum / tickSum : 0, threads: threads)
        if let kinds, kinds.order.count == threads.count {
            (usage.threads, usage.fastCount) = (kinds.order.map { threads[$0] }, kinds.fast)
        }
        return usage
    }
}
